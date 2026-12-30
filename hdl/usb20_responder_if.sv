// SPDX-License-Identifier: Apache-2.0
package usb20_responder_pkg;
  timeunit 1ns; timeprecision 1ps;
  class packet;
    bit [63:0] address;
    bit [31:0] id,meta,code;
    bit write;
    int unsigned delay_cycles,count;
    logic [31:0] data[$],mask[$],side[$];
    function logic [31:0] word(int unsigned i);
      return i<data.size()?data[i]:0;
    endfunction
    function logic [31:0] strobe(int unsigned i);
      return i<mask.size()?mask[i]:'1;
    endfunction
    function logic [31:0] aux(int unsigned i);
      return i<side.size()?side[i]:0;
    endfunction
  endclass
endpackage

interface usb20_responder_if  (
  input logic clk,rst_n,
  input logic dp_in,dm_in,output wire dp_out,dm_out,oe
);
  timeunit 1ns; timeprecision 1ps;
  import usb20_responder_pkg::*;
  mailbox #(packet) requests=new();
  mailbox #(packet) replies=new();
  bit blocking_reply=0;
  bit running=0;
  int unsigned reset_epoch=0;
  task automatic next_reply(output packet p);
    if(blocking_reply) replies.get(p);
    else if(!replies.try_get(p)) p=new();
  endtask

  usb20_if link(clk,rst_n);
  bit high_speed=0;
  assign link.dp_in=dp_in;
  assign link.dm_in=dm_in;
  assign dp_out=link.dp_out;
  assign dm_out=link.dm_out;
  assign oe=link.oe;
  packet descriptors[int],in_queue[16][$];
  logic [31:0] control[$];
  int unsigned max_packet=64,device_address,configuration,frame_number;
  int pending_address;
  bit [15:0] in_toggle,out_toggle,stalled;
  bit [15:0] iso_in=0,iso_out=0;
  int unsigned host_ack_timeout=4096;
  task automatic send_packet(input int pid,input logic [31:0] bytes[$]);
    logic [31:0] unused[$],resp[$];
    int unsigned status;
    repeat(2) link.tick();
    link.transfer_block(pid,0,0,0,0,bytes,unused,resp,status);
  endtask
  task automatic chirp(input bit host,input int unsigned ticks,pairs);
    link.oe=1;
    repeat(host?pairs:1) begin
      link.dp_out=0; link.dm_out=1; repeat(ticks) link.tick();
      if(host) begin link.dp_out=1; link.dm_out=0; repeat(ticks) link.tick(); end
    end
    link.oe=0;
  endtask

  task automatic idle();
    link.idle(); device_address=0; pending_address=-1; configuration=0; in_toggle=0; out_toggle=0; control.delete(); stalled=0;
  endtask

  task automatic respond();
    packet q,r;
    logic [31:0] payload[$],info[$];
    int unsigned rc,ep,pid;
    link.high_speed=high_speed;
    link.capture_frame(payload,info,rc);
    if(rc || !info.size() || !payload.size()) return;
    pid=info[0]; ep=payload[0][10:7];
    if(pid==5) begin frame_number=payload[0]; return; end
    if(payload[0][6:0]!=device_address || !(pid inside {1,9,13})) return;
    q=new(); q.id=ep; q.meta=pid; q.write=pid!=9;
    if(pid==9) begin
      int n;
      requests.put(q);
      if(stalled[ep]) begin send_packet(14,{}); return; end
      if(ep==0) begin
        payload.delete(); n=control.size()<max_packet?control.size():max_packet;
        for(int i=0;i<n;i++) payload.push_back(control[i]);
      end else begin
        if(!in_queue[ep].size()) begin
          if(iso_in[ep]) send_packet(3,{}); else send_packet(10,{});
          return;
        end
        payload=in_queue[ep][0].data;
      end
      if(ep!=0 && iso_in[ep]) begin
        send_packet(3,payload); void'(in_queue[ep].pop_front()); return;
      end
      send_packet(in_toggle[ep]?11:3,payload);
      rc=1;
      fork
        link.capture_frame(payload,info,rc);
        repeat(host_ack_timeout) link.tick();
      join_any
      disable fork;
      if(!rc && info.size() && info[0]==2) begin
        in_toggle[ep]=!in_toggle[ep];
        if(ep==0) begin
          repeat(n) void'(control.pop_front());
          if(pending_address>=0) begin device_address=pending_address; pending_address=-1; end
        end else void'(in_queue[ep].pop_front());
      end
    end else begin
      link.capture_frame(payload,info,rc);
      if(rc || !info.size() || !(info[0] inside {3,11})) return;
      if(ep!=0 && iso_out[ep] && pid==1) begin
        q.data=payload; requests.put(q); return;
      end
      if(pid==13) begin
        if(ep || payload.size()!=8 || info[0]!=3) return;
        in_toggle[0]=1; out_toggle[0]=1; stalled[0]=0; control.delete(); pending_address=-1;
        case(payload[1])
          5: pending_address=payload[2][6:0];
          6: begin
            int key,length;
            key=payload[3]*256+payload[2]; length=payload[6]+256*payload[7];
            if(descriptors.exists(key)) begin
              foreach(descriptors[key].data[i]) if(i<length) control.push_back(descriptors[key].data[i]);
            end else stalled[0]=1;
          end
          8: control.push_back(configuration);
          9: configuration=payload[2];
          0: begin control.push_back(0); control.push_back(0); end
          default: stalled[0]=1;
        endcase
      end else begin
        if(stalled[ep]) begin send_packet(14,{}); return; end
        if(info[0]!=(out_toggle[ep]?11:3)) begin send_packet(2,{}); return; end
        out_toggle[ep]=!out_toggle[ep];
      end
      q.data=payload; requests.put(q); send_packet(2,{});
    end
  endtask

  task automatic serve();
    if(running) $fatal(1,"Responder already active");
    running=1;
    idle();
    forever begin
      wait(rst_n===1);
      fork
        begin forever respond(); end
        wait(rst_n!==1);
      join_any
      disable fork;
      idle();
      reset_epoch++;
    end
  endtask
endinterface
