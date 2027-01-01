// SPDX-License-Identifier: Apache-2.0


usb20_service_types::interface_map interfaces[bit [6:0]];
function automatic bit register_configuration(input bit [6:0] addr,input logic [31:0] bytes[$]);
  usb20_service_types::interface_map m;
  if(interfaces.exists(addr)) m=interfaces[addr]; else m=new();
  if(!m.install(bytes)) return 0;
  interfaces[addr]=m;
  return 1;
endfunction

// DATA toggle and pending PING state belong to the addressed pipe.
typedef bit [11:0] bulk_key_t;
bit bulk_toggle[bulk_key_t],bulk_ping[bulk_key_t];
function automatic void reset_bulk_endpoint(input bit [6:0] addr,input bit [3:0] ep,input bit rd);
  bulk_key_t key;
  key={addr,ep,rd}; bulk_toggle.delete(key); bulk_ping.delete(key);
endfunction
function automatic void reset_bulk_device(input bit [6:0] addr);
  for(int i=1;i<16;i++) begin
    reset_bulk_endpoint(addr,i,0); reset_bulk_endpoint(addr,i,1);
  end
endfunction
function automatic void reset_bulk();
  bulk_toggle.delete(); bulk_ping.delete(); interfaces.delete();
endfunction
always @(negedge rst_n) reset_bulk();

task automatic transfer_block(
  input int unsigned pid, addr, ep, frame_number, reset_bits,
  inout logic [31:0] words[$],
  input logic [31:0] masks[$],
  output logic [31:0] responses[$],
  output int unsigned status
);
  status=0; responses.delete();
  begin : execute_block
  logic [31:0] tmp;
  bit [15:0] crc;
  bit mix;
  bit [7:0] b;
  if(reset_bits) begin
    clear_host_lpm();
    reset_bulk();
    oe=1; dp_out=0; dm_out=0; repeat(reset_bits) tick();
    oe=0; return;
  end
  if(pid>15 || addr>127 || ep>15 || frame_number>2047) begin status=1; return; end
  if(((pid inside {4,12}) && high_speed) || pid inside {1,9,13,2,10,14,6}) begin transfer(pid[3:0],addr[6:0],ep[3:0],tmp); return; end
  if(!(pid inside {3,11,7,15,5}) || words.size()>(high_speed?1024:1023)) begin status=1; return; end
  oe=1; dp_out=1; dm_out=0; ones=0;
  repeat(high_speed?31:7) emit_bit(0); emit_bit(1);
  b={~pid[3:0],pid[3:0]};
  for(int i=0;i<8;i++) emit_bit(b[i]);
  if(pid==5) begin
    crc=31;
    for(int i=0;i<11;i++) begin
      mix=crc[0]^frame_number[i]; crc>>=1; if(mix) crc^=16'h14;
      emit_bit(frame_number[i]);
    end
    for(int i=0;i<5;i++) emit_bit(!crc[i]);
  end else begin
    crc='1;
    foreach(words[j]) for(int i=0;i<8;i++) begin
      mix=crc[0]^words[j][i]; crc>>=1; if(mix) crc^=16'ha001;
      emit_bit(words[j][i]);
    end
    for(int i=0;i<16;i++) emit_bit(!crc[i]);
  end
  finish_packet(pid==5);
  end
endtask

function automatic int unsigned transaction_cost(int unsigned octets);
  return (high_speed?320:144)+((octets*8+32)*7+5)/6;
endfunction
int unsigned capture_timeout=0;
usb20_service_types::iso_pipe iso_rx;
realtime last_packet_sop;

task automatic capture_frame(output logic [31:0] words[$],responses[$],
                             output int unsigned status,input int unsigned timeout_override=0,start_budget=0,
                             input bit accept_ext=0,expect_lpm=0);
  bit done;
  fork begin
    fork
      begin receive_packet(words,responses,status,start_budget,accept_ext,expect_lpm); done=1; end
      repeat(timeout_override?timeout_override:
             capture_timeout?capture_timeout:transaction_cost(1024)+512) tick();
    join_any
    disable fork;
  end join
  if(!done) begin status=3; words.delete(); responses.delete(); oe=0; end
endtask
// Wait first for the resolved bus to return to idle, then for packet start.
task automatic await_packet_start(input logic [1:0] idle_level,input int unsigned budget,
                                  output bit started);
  int unsigned waited;
  bit seen_idle;
  waited=0; seen_idle=0; started=0;
  forever begin
    if({dp_in,dm_in}===idle_level) seen_idle=1;
    else if(seen_idle) begin started=1; return; end
    if(budget && waited>=budget) return;
    sample_edge();
    waited++;
  end
endtask

// Capture from resolved bus inputs. The UVM driver supplies the watchdog.
task automatic receive_packet(
    output logic [31:0] words[$],
    output logic [31:0] responses[$],
    output int unsigned status,input int unsigned start_budget=0,
    input bit accept_ext=0,expect_lpm=0);

  logic stream[$];
  logic last_dp,v,mix;
  logic [7:0] b;
  logic [15:0] crc;
  int run_len,n;
  bit started,lpm_subpacket;
  status=0; words.delete(); responses.delete(); oe=0;
  if(high_speed) begin
    logic raw[$];
    int sync_bits,eop;
    await_packet_start(2'b00,start_budget,started);
    if(!started) begin status=3; return; end
    last_packet_sop=$realtime;
    last_dp=1;
    while({dp_in,dm_in}!==2'b00) begin
      if($isunknown({dp_in,dm_in}) || dp_in==dm_in || raw.size()>9800) begin status=2; return; end
      raw.push_back(dp_in==last_dp); last_dp=dp_in;
      sample_edge();
    end
    sync_bits=0;
    while(sync_bits<raw.size() && !raw[sync_bits]) sync_bits++;
    if(sync_bits<11 || sync_bits>31 || raw.size()<sync_bits+17) begin status=2; return; end
    eop=1;
    while(eop<raw.size() && raw[raw.size()-eop]) eop++;
    if(eop!=8 && eop!=40) begin status=2; return; end
    repeat(7) stream.push_back(0);
    run_len=0;
    for(int i=sync_bits;i<raw.size()-eop;i++) begin
      if(run_len==6) begin
        if(raw[i]) begin status=2; return; end
        run_len=0;
      end else begin
        stream.push_back(raw[i]); run_len=raw[i]?run_len+1:0;
      end
    end
    if(stream.size()<16 || ({stream[11],stream[10],stream[9],stream[8]}==5)!=(eop==40)) status=2;
  end else begin
  await_packet_start(2'b10,start_budget,started);
  if(!started) begin status=3; return; end
  last_packet_sop=$realtime;
  last_dp=1; run_len=0;
  while({dp_in,dm_in}!==2'b00) begin
    if($isunknown({dp_in,dm_in}) || dp_in==dm_in || stream.size()>8224) begin status=2; return; end
    v=dp_in==last_dp; last_dp=dp_in;
    if(run_len==6) begin
      if(v) begin status=2; return; end
      run_len=0;
    end else begin
      stream.push_back(v); run_len=v?run_len+1:0;
      if(fs_pre_decode && stream.size()==16) begin
        logic [15:0] pre_header;
        for(int k=0;k<16;k++) pre_header[k]=stream[k];
        if(pre_header===16'h3c80) begin responses.push_back(12); return; end
      end
      if(iso_rx!=null && stream.size()%8==0) begin
        logic [7:0] octet;
        n=stream.size();
        if(n==8 || n==16) begin
          for(int k=0;k<8;k++) octet[k]=stream[n-8+k];
          if(octet!==(n==8?8'h80:8'hc3)) begin status=2; return; end
        end else if(n>=40) begin
          // Two trailing bytes could still be CRC16.
          if(iso_rx.octets.size()>=1023) begin status=2; return; end
          for(int k=0;k<8;k++) octet[k]=stream[n-24+k];
          iso_rx.octets.push_back(octet);
        end
      end
    end
    sample_edge();
  end
  sample_edge(); if({dp_in,dm_in}!==2'b00) status=2;
  sample_edge(); if({dp_in,dm_in}!==2'b10) status=2;
  end
  n=stream.size();
  if(run_len==6 || n<16 || n%8) begin status=2; return; end
  for(int j=0;j<8;j++) b[j]=stream[j];
  if(b!=8'h80) status=2;
  for(int j=0;j<8;j++) b[j]=stream[8+j];
  if(b[7:4]!==~b[3:0]) status=2;
  responses.push_back(b[3:0]);
  lpm_subpacket=expect_lpm && b==8'hc3 && n==32;
  if(lpm_subpacket) responses.push_back(1);
  // PING and EXT have token payloads despite their special PID group.
  if(b==8'hb4 && !high_speed) begin status=2; return; end
  case((b==8'hb4 || (accept_ext && b==8'hf0) || lpm_subpacket) ? 2'd1 : b[1:0])
    0: begin
      if(high_speed && b==8'h3c && n==16) return;
      if(!high_speed || b!=8'h78 || n!=40) begin status=2; return; end
      crc=31; words.push_back(0);
      for(int j=0;j<19;j++) begin
        words[0][j]=stream[16+j];
        mix=crc[0]^stream[16+j]; crc>>=1; if(mix) crc^=16'h14;
      end
      for(int j=0;j<5;j++) if(stream[35+j]!==!crc[j]) status=2;
    end
    3: begin
      if(n<32 || n>(high_speed?8224:8216)) begin status=2; return; end
      crc='1;
      for(int i=16;i<n-16;i++) begin
        mix=crc[0]^stream[i]; crc>>=1; if(mix) crc^=16'ha001;
        if(i%8==0) words.push_back(0);
        words[(i-16)/8][i%8]=stream[i];
      end
      for(int j=0;j<16;j++) if(stream[n-16+j]!==!crc[j]) status=2;
    end
    1: begin
      if(n!=32) begin status=2; return; end
      crc=31; words.push_back(0);
      for(int j=0;j<11;j++) begin
        words[0][j]=stream[16+j];
        mix=crc[0]^stream[16+j]; crc>>=1; if(mix) crc^=16'h14;
      end
      for(int j=0;j<5;j++) if(stream[27+j]!==!crc[j]) status=2;
    end
    2: if(n!=16) status=2;
    default: status=2;
  endcase

endtask


task automatic host_emit(input int unsigned pid,addr,ep,frame_no,input logic [31:0] data[$]);
  logic [31:0] unused[$],info[$];
  int unsigned status;
  transfer_block(pid,addr,ep,frame_no,0,data,unused,info,status);
endtask
task automatic run_hs_test_mode(input bit [2:0] selector,input bit upstream);
  logic [31:0] test_data[$],words[$],info[$];
  const byte unsigned tail[16]='{8'h7f,8'hbf,8'hdf,8'hef,8'hf7,8'hfb,8'hfd,8'hfc,
                                  8'h7e,8'hbf,8'hdf,8'hef,8'hf7,8'hfb,8'hfd,8'h7e};
  int unsigned status;
  high_speed=1;
  case(selector)
    1,2: begin
      {dp_out,dm_out}=selector==1?2'b10:2'b01;
      oe=1;
      wait(rst_n!==1);
    end
    3: begin
      oe=0;
      if(upstream) forever begin
        capture_frame(words,info,status);
        if(!status && info.size() && info[0]==9 && words.size()) begin
          repeat(2) tick();
          host_emit(10,0,0,0,{});
        end
      end else wait(rst_n!==1);
    end
    4: begin
      repeat(9) test_data.push_back(0);
      repeat(8) test_data.push_back(8'haa);
      repeat(8) test_data.push_back(8'hee);
      test_data.push_back(8'hfe);
      repeat(11) test_data.push_back(8'hff);
      foreach(tail[i]) test_data.push_back(32'(tail[i]));
      forever begin
        host_emit(3,0,0,0,test_data);
        repeat(16) tick();
      end
    end
    default: ;
  endcase
  idle();
endtask

task automatic host_packet(input int unsigned pid,addr,ep,frame_no,input logic [31:0] data[$]);
  host_emit(pid,addr,ep,frame_no,data);
  repeat(2) tick();
endtask
task automatic host_emit_pre();
  const bit [7:0] pid=8'h3c;
  fs_low_speed_active=0;
  tick();
  dp_out=1; dm_out=0; ones=0; oe=1;
  repeat(7) emit_bit(0);
  emit_bit(1);
  for(int i=0;i<8;i++) emit_bit(pid[i]);
  dp_out=1; dm_out=0;
  repeat(4) tick();
  fs_low_speed_active=1;
  tick();
endtask

task automatic host_ls_transaction(input int unsigned token,addr,ep,input bit toggle,
    inout logic [31:0] data[$],output int unsigned response_pid);
  logic [31:0] bytes[$],info[$];
  int unsigned status;
  response_pid=0;
  if(rst_n!==1 || high_speed || oe!==0 || !(token inside {1,9,13}) ||
     addr>127 || ep>15 || (token!=9 && data.size()>8) ||
     (token==13 && (ep || toggle || data.size()!=8))) return;
  fork begin
    fork
      begin
        host_emit_pre();
        host_emit(token,addr,ep,0,{});
        if(token!=9) begin
          repeat(2) tick();
          host_emit_pre();
          host_emit(toggle?11:3,0,0,0,data);
        end
        capture_frame(bytes,info,status,160);
        if(!status && info.size()) begin
          if(token==9 && info[0] inside {3,11} && bytes.size()<=8) begin
            repeat(2) tick();
            host_emit_pre();
            host_emit(2,0,0,0,{});
            if(info[0]==(toggle?11:3)) begin
              data=bytes;
              response_pid=info[0];
            end
          end else if(info[0] inside {2,10,14}) response_pid=info[0];
        end
        repeat(2) tick();
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  fs_low_speed_active=0;
  oe=0;
  if(rst_n!==1) response_pid=0;
endtask

// Send LPM while this caller owns the host link. Retry only errors and timeouts.
task automatic host_lpm_request(
    input logic [6:0] addr,input logic [3:0] ep,
    input usb20_chk_pkg::lpm_attributes_t attributes,
    output bit [3:0] response_pid,output int unsigned status,
    input int unsigned response_ticks=0,max_attempts=1,input bit besl_mode=0);
  import usb20_chk_pkg::*;
  logic [31:0] bytes[$],info[$];
  int unsigned wait_ticks,rx_status;
  realtime token_finished;
  bit completed;
  response_pid=0; status=1; completed=0;
  if(rst_n!==1 || oe!==0 || fs_low_speed_active || host_lpm_in_l1 ||
     (high_speed && lpm_low_speed) ||
     $isunknown({addr,ep,attributes}) || ep!=0 || attributes.reserved!=0 ||
     response_ticks>32'hffff_ffbf || !(max_attempts inside {[1:3]})) return;
  wait_ticks=response_ticks ? response_ticks :
    (high_speed ? LPM_HS_RESPONSE_TICKS : LPM_FS_RESPONSE_TICKS);

  fork begin
    fork
      begin
        for(int attempt=0;attempt<max_attempts;attempt++) begin
          emit_packet_pid(EXT_PID);
          emit_token_payload({ep,addr});
          finish_packet(0);
          // Consecutive HS host packets use the longer host transmit gap.
          repeat(high_speed?88:2) tick();
          emit_packet_pid(LPM_SUBPID);
          emit_token_payload(attributes);
          finish_packet(0);
          token_finished=$realtime;
          capture_frame(bytes,info,rx_status,wait_ticks+64,wait_ticks);
          status=rx_status;
          if(!rx_status) begin
            if(info.size()!=1 || bytes.size() || $isunknown(info[0]) ||
               !(info[0] inside {2,6,14})) status=2;
            else response_pid=info[0][3:0];
          end
          if(response_pid==2 && attributes.link_state==1) begin
            host_lpm_accepted=attributes;
            host_lpm_besl=besl_mode; host_lpm_service_at=0;
            host_lpm_residency_until=$realtime+60us;
            host_lpm_in_l1=1;
            if(high_speed) begin #9us; hs_full_speed_term=1; end
            break;
          end
          // Leave the receive-to-transmit gap before another service or retry.
          repeat(high_speed?8:2) tick();
          if(!status || $realtime-token_finished>=(lpm_low_speed?LPM_LS_RETRY_START:8us) ||
             {dp_in,dm_in}!== (high_speed?2'b00:2'b10))
            break;
        end
        completed=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!completed || rst_n!==1) begin
    oe=0; response_pid=0; status=4; clear_host_lpm();
  end
endtask

task automatic host_transaction(input int unsigned token,addr,ep,input bit toggle,
  inout logic [31:0] data[$],output int unsigned response_pid,input bit low_speed_via_hub=0);
  logic [31:0] info[$],bytes[$];
  int unsigned status;
  response_pid=0;
  if(low_speed_via_hub) begin
    host_ls_transaction(token,addr,ep,toggle,data,response_pid);
    return;
  end
  if(!(token inside {1,9,13}) && !(high_speed && token==4)) return;
  if(token==9 || token==4) host_emit(token,addr,ep,0,{});
  else begin
    host_packet(token,addr,ep,0,{});
    host_emit(toggle?11:3,0,0,0,data);
  end
  capture_frame(bytes,info,status);
  if(status || !info.size()) begin repeat(2) tick(); return; end
  response_pid=info[0];
  if(token==4 && !(response_pid inside {2,10,14})) response_pid=0;
  if(token==9 && (response_pid inside {3,11})) begin
    repeat(2) tick(); host_packet(2,0,0,0,{});
    if(response_pid==(toggle?11:3)) data=bytes; else response_pid=0;
  end else repeat(2) tick();
endtask
task automatic control_request(input int unsigned addr,input bit [63:0] setup_bytes,
  input int unsigned max_packet,inout logic [31:0] data[$],output bit ok,
  input bit low_speed_via_hub=0,input int unsigned in_nak_retries=0);
  logic [31:0] payload[$];
  int unsigned pid,n;
  bit toggle;
  ok=0; toggle=1; n=setup_bytes[63:48];
  if(!max_packet || (low_speed_via_hub && (max_packet!=8 || high_speed)) || (!setup_bytes[7] && n>data.size())) return;
  for(int i=0;i<8;i++) payload.push_back(setup_bytes[8*i+:8]);
  host_transaction(13,addr,0,0,payload,pid,low_speed_via_hub); if(pid!=2) return;
  if(setup_bytes[7]) data.delete();
  for(int j=0;j<n;j+=max_packet) begin
    payload.delete();
    if(setup_bytes[7]) begin
      host_transaction(9,addr,0,toggle,payload,pid,low_speed_via_hub);
      for(int unsigned retry=0;pid==10 && retry<in_nak_retries;retry++)
        host_transaction(9,addr,0,toggle,payload,pid,low_speed_via_hub);
      if(pid!=(toggle?11:3)) return;
      foreach(payload[k]) if(data.size()<n) data.push_back(payload[k]);
      if(payload.size()<max_packet) break;
    end else begin
      for(int k=j;k<n && k<j+max_packet;k++) payload.push_back(data[k]);
      host_transaction(1,addr,0,toggle,payload,pid,low_speed_via_hub); if(pid!=2) return;
    end
    toggle=!toggle;
  end
  payload.delete();
  if(setup_bytes[7] && n) begin host_transaction(1,addr,0,1,payload,pid,low_speed_via_hub); ok=pid==2; end
  else begin host_transaction(9,addr,0,1,payload,pid,low_speed_via_hub); ok=pid==11 && payload.size()==0; end
  if(ok && setup_bytes[15:0]==16'h0102 && setup_bytes[31:16]==0)
    reset_bulk_endpoint(addr,setup_bytes[35:32],setup_bytes[39]);
  if(ok && setup_bytes[15:0]==16'h0900) begin
    reset_bulk_device(addr);
    if(interfaces.exists(addr)) interfaces[addr].configure(setup_bytes[23:16]);
  end
  if(ok && setup_bytes[15:0]==16'h0b01 && interfaces.exists(addr)) begin
    bit [31:0] changed;
    changed=interfaces[addr].switch_to(setup_bytes[39:32],setup_bytes[23:16]);
    for(int i=1;i<16;i++) begin
      if(changed[i]) reset_bulk_endpoint(addr,i,0);
      if(changed[16+i]) reset_bulk_endpoint(addr,i,1);
    end
  end
endtask


task automatic hub_lpm_port(input usb20_chk_pkg::hub_lpm_action_t action,
    input bit [6:0] hub_addr,input bit [3:0] port_no,input bit [6:0] device_addr,
    input bit [3:0] hird,input bit remote_wake,input int unsigned mps,nak_retries,
    output byte unsigned completion_code,output int unsigned status);
  import usb20_chk_pkg::*;
  bit [63:0] setup;
  bit ok;
  logic [31:0] data[$];
  status=1; completion_code=0;
  if(rst_n!==1 || !hub_addr || !port_no || fs_low_speed_active ||
     (high_speed ? mps!=64 : !(mps inside {8,16,32,64}))) return;
  case(action)
    HUB_LPM_ENTER: setup={16'd1,remote_wake,device_addr,hird,port_no,16'd10,16'h0ca3};
    HUB_LPM_RESUME: setup={16'd0,8'd0,hird,port_no,16'd10,16'h0123};
    HUB_LPM_ACK_CHANGE: setup={16'd0,12'd0,port_no,16'd23,16'h0123};
    default: return;
  endcase
  control_request(hub_addr,setup,mps,data,ok,0,nak_retries);
  status=2;
  if(!ok) return;
  if(action==HUB_LPM_ENTER) begin
    status=3;
    if(data.size()!=1 || $isunknown(data[0]) ||
       !(data[0] inside {32'h00,32'h10,32'h11,32'h30})) return;
    completion_code=data[0][7:0];
  end
  status=0;
endtask

task automatic set_hub_descriptor(input bit [6:0] addr,input int unsigned max_packet,
    input logic [31:0] descriptor[$],output bit ok);
  logic [31:0] data[$];
  ok=0;
  if(fs_low_speed_active || (high_speed ? max_packet!=64 : !(max_packet inside {8,16,32,64})) ||
     !usb20_service_types::has_hub_descriptor_layout(descriptor)) return;
  data=descriptor;
  control_request(addr,{16'(descriptor.size()),16'h0000,16'h2900,16'h0720},max_packet,data,ok);
endtask

task automatic read_string_descriptor(input logic [6:0] addr,input logic [7:0] index,
    input logic [15:0] langid,input int unsigned max_packet,
    output logic [15:0] units[$],output int unsigned status,
    input bit low_speed_via_hub=0,input int unsigned in_nak_retries=0);
  logic [31:0] bytes[$];
  logic [15:0] values[$];
  logic [15:0] value;
  bit ok;
  units.delete();
  status=1;
  if(rst_n!==1 || $isunknown({addr,index,langid,max_packet}) ||
     ((index==0)!=(langid==0)) || (low_speed_via_hub && high_speed) ||
     ((fs_low_speed_active || low_speed_via_hub)?max_packet!=8:
      high_speed?max_packet!=64:!(max_packet inside {8,16,32,64}))) return;

  control_request(addr,{16'd254,langid,8'h03,index,16'h0680},
                  max_packet,bytes,ok,low_speed_via_hub,in_nak_retries);
  status=2;
  if(!ok) return;
  status=3;
  if(index==0) begin
    if(bytes.size()<4 || !usb20_service_types::has_string_descriptor_layout(bytes)) return;
  end else if(!usb20_service_types::valid_string_descriptor(bytes)) return;

  for(int i=2;i<bytes.size();i+=2) begin
    value={bytes[i+1][7:0],bytes[i][7:0]};
    if(index==0 && value==0) return;
    values.push_back(value);
  end
  units=values;
  status=0;
endtask

task automatic set_string_descriptor(input bit [6:0] addr,input logic [7:0] index,
    input logic [15:0] langid,input int unsigned max_packet,
    input logic [31:0] descriptor[$],output bit ok,input bit low_speed_via_hub=0);
  logic [31:0] data[$];
  ok=0;
  if(!addr || $isunknown({index,langid}) || !index || !langid ||
     ((fs_low_speed_active || low_speed_via_hub)?max_packet!=8:
      high_speed?max_packet!=64:!(max_packet inside {8,16,32,64})) ||
     !usb20_service_types::valid_string_descriptor(descriptor)) return;
  data=descriptor;
  control_request(addr,{16'(data.size()),langid,8'h03,index,16'h0700},
                  max_packet,data,ok,low_speed_via_hub);
endtask

// Manage one TT on the exclusive upstream host link at a scheduling boundary.
task automatic hub_tt_control(input usb20_service_types::tt_action_t action,
    input usb20_service_types::tt_request_t request,
    output usb20_service_types::tt_result_t result,output logic [31:0] snapshot[$],
    output int unsigned status);
  import usb20_service_types::*;
  bit [15:0] value,index;
  bit ok;
  logic [31:0] empty[$];
  result='0; snapshot.delete(); status=1;
  if(rst_n!==1 || !high_speed || fs_low_speed_active || $isunknown({action,request}) ||
     !request.hub_addr || !request.tt_index || (request.shared && request.tt_index!=1) ||
     !(action inside {TT_CLEAR_BUFFER,TT_RESET,TT_GET_STATE,TT_STOP,TT_RECOVER})) return;
  if(action==TT_CLEAR_BUFFER && !(request.endpoint_type inside {0,2})) return;
  if((action==TT_GET_STATE && request.snapshot_length<4) ||
     (action==TT_RECOVER && request.snapshot_length inside {[1:3]})) return;
  index={9'b0,request.tt_index};
  value={request.read_dir,2'b00,request.endpoint_type,request.device_addr,request.endpoint};

  if(action==TT_CLEAR_BUFFER) begin
    control_request(request.hub_addr,{16'd0,index,value,16'h0823},64,empty,ok);
    result.clear_done=ok; status=ok?0:2;
    return;
  end
  if(action inside {TT_STOP,TT_RECOVER}) begin
    control_request(request.hub_addr,{16'd0,index,16'd0,16'h0b23},64,empty,ok);
    result.stop_done=ok;
    if(!ok || action==TT_STOP) begin status=ok?0:2; return; end
  end
  status=0;
  if(action==TT_GET_STATE || (action==TT_RECOVER && request.snapshot_length)) begin
    control_request(request.hub_addr,{request.snapshot_length,index,16'd0,16'h0aa3},64,snapshot,ok);
    result.snapshot_done=ok && snapshot.size()>=4;
    if(!result.snapshot_done) begin snapshot.delete(); status=3; end
  end
  if(action inside {TT_RESET,TT_RECOVER}) begin
    if(rst_n===1) begin
      control_request(request.hub_addr,{16'd0,index,16'd0,16'h0923},64,empty,ok);
      result.reset_done=ok;
    end
    if(!result.reset_done) status=4;
  end
endtask

// Decode chirp durations using a reference clock selected by the integration.
task automatic detect_chirps(input int unsigned min_ticks,max_ticks,timeout_ticks,output bit locked);
  int unsigned duration,good;
  bit expect_k;
  locked=0; good=0; duration=0; expect_k=1;
  repeat(timeout_ticks) begin
    tick();
    if({dp_in,dm_in}===(expect_k?2'b01:2'b10)) duration++;
    else begin
      if(duration>=min_ticks && duration<=max_ticks) begin
        good++; expect_k=!expect_k;
        if(good==6) begin locked=1; high_speed=1; return; end
      end else begin good=0; expect_k=1; end
      duration=({dp_in,dm_in}===(expect_k?2'b01:2'b10))?1:0;
    end
  end
endtask

task automatic enumerate_device(input bit [6:0] new_addr, input int unsigned recovery_ticks,
  output logic [31:0] device_desc[$],config_desc[$], output bit success);
  logic [31:0] bufq[$];
  bit ok;
  int mps,n;
  success=0; device_desc.delete(); config_desc.delete();
  if(!new_addr) return;
  interfaces.delete(new_addr);
  control_request(0,64'h0008_0000_0100_0680,8,bufq,ok);
  if(!ok || bufq.size()!=8 || bufq[1]!=1) return;
  mps=bufq[7]; if(!(mps inside {8,16,32,64})) return;
  control_request(0,{32'b0,9'b0,new_addr,16'h0500},mps,bufq,ok);
  if(!ok) return;
  repeat(recovery_ticks) tick();
  control_request(new_addr,64'h0012_0000_0100_0680,mps,device_desc,ok);
  if(!ok || device_desc.size()!=18 || device_desc[1]!=1) return;
  control_request(new_addr,64'h0009_0000_0200_0680,mps,bufq,ok);
  if(!ok || bufq.size()!=9 || bufq[1]!=2) return;
  n=bufq[2]+256*bufq[3]; if(n<9 || !bufq[5]) return;
  control_request(new_addr,{n[15:0],48'h0000_0200_0680},mps,config_desc,ok);
  if(!ok || config_desc.size()!=n || !register_configuration(new_addr,config_desc)) return;
  control_request(new_addr,{32'b0,8'b0,config_desc[5][7:0],16'h0900},mps,bufq,success);
endtask

// Period and phase are in frames (FS) or microframes (HS). One descriptor per periodic endpoint.
typedef usb20_service_types::periodic_ep periodic_ep;
typedef struct packed {int unsigned mps,transactions;} iso_shape_t;
iso_shape_t iso_shapes[bulk_key_t];
function automatic bit configure_iso(input int unsigned addr,ep,input bit rd,
    input int unsigned mps,transactions);
  bulk_key_t key;
  if(addr>127 || !ep || ep>15) return 0;
  key={addr[6:0],ep[3:0],rd};
  if(!mps && !transactions) begin iso_shapes.delete(key); return 1; end
  if(!mps || mps>1024 || !transactions || transactions>3 ||
     (transactions==2 && mps<513) || (transactions==3 && mps<683)) return 0;
  iso_shapes[key]='{mps,transactions};
  return 1;
endfunction

function automatic int unsigned iso_data_pid(input int unsigned number);
  case(number)
    1: return 3;
    2: return 11;
    3: return 7;
    default: return 0;
  endcase
endfunction

task automatic iso_service(inout periodic_ep e,input iso_shape_t shape);
  logic [31:0] chunk[$],assembled[$],info[$];
  int unsigned total,rc,pid;
  e.response=0;
  if(e.read_dir) begin
    e.bytes.delete();
    total=shape.transactions;
    for(int i=0;i<total;i++) begin
      host_packet(9,e.addr,e.ep,0,{});
      capture_frame(chunk,info,rc);
      if(rc || !info.size()) return;
      pid=info[0];
      if(!i) begin
        case(pid)
          3: total=1;
          11: total=2;
          7: total=3;
          default: return;
        endcase
      end
      if(total>shape.transactions || pid!=iso_data_pid(total-i) ||
         chunk.size()>shape.mps || (i+1<total && chunk.size()!=shape.mps)) return;
      foreach(chunk[j]) assembled.push_back(chunk[j]);
      repeat(2) tick();
    end
    e.bytes=assembled; e.response=3;
  end else begin
    if(e.bytes.size()>shape.mps*shape.transactions) return;
    foreach(e.bytes[j]) if($isunknown(e.bytes[j]) || e.bytes[j]>255) return;
    total=e.bytes.size()?(e.bytes.size()+shape.mps-1)/shape.mps:1;
    for(int i=0;i<total;i++) begin
      chunk.delete();
      for(int j=i*shape.mps;j<(i+1)*shape.mps && j<e.bytes.size();j++)
        chunk.push_back(e.bytes[j]);
      pid=i+1<total?15:iso_data_pid(total);
      host_packet(1,e.addr,e.ep,0,{});
      host_packet(pid,0,0,0,chunk);
      e.response=pid;
    end
  end
endtask

iso_shape_t interrupt_shapes[bulk_key_t];

function automatic bit configure_interrupt(input int unsigned addr,ep,input bit rd,
    input int unsigned mps,transactions);
  bulk_key_t key;
  if($isunknown({addr,ep,mps,transactions}) || addr>127 || !ep || ep>15) return 0;
  key={addr[6:0],ep[3:0],rd};
  if(!mps && !transactions) begin interrupt_shapes.delete(key); return 1; end
  if(!mps || mps>1024 || !transactions || transactions>3 ||
     (transactions==2 && mps<513) || (transactions==3 && mps<683)) return 0;
  interrupt_shapes[key]='{mps,transactions};
  return 1;
endfunction

// One transaction per loop iteration, including retries and duplicates.
task automatic interrupt_slot(inout periodic_ep e,input iso_shape_t shape,
    input int unsigned ticks_per_slot,ref int unsigned ticks);
  logic [31:0] chunk[$],info[$],out_q[$];
  int unsigned rc,pid,n,cost;
  if(e.response==14) return;
  cost=transaction_cost(shape.mps);
  if(e.cost_ticks>cost) cost=e.cost_ticks;
  e.response=0;
  if(!e.read_dir) begin
    if(!e.bytes.size()) return;
    foreach(e.bytes[j]) if($isunknown(e.bytes[j]) || e.bytes[j]>255) begin
      e.missed++; return;
    end
  end
  for(int i=0;i<shape.transactions;i++) begin
    if(64'(ticks)+cost>ticks_per_slot) begin e.missed++; return; end
    if(e.read_dir) begin
      host_emit(9,e.addr,e.ep,0,{});
      capture_frame(chunk,info,rc);
      pid=rc || !info.size()?0:info[0];
      if(pid inside {3,11}) begin
        if(chunk.size()>shape.mps || 64'(e.bytes.size())+chunk.size()>32'h7fffffff) begin
          e.response=0; e.missed++; return;
        end
        repeat(2) tick();
        host_packet(2,0,0,0,{});
        if(pid!=(e.toggle?11:3)) begin e.response=0; continue; end
        foreach(chunk[j]) e.bytes.push_back(chunk[j]);
        e.response=pid; e.toggle=!e.toggle;
        if(chunk.size()<shape.mps) return;
      end else begin
        repeat(2) tick();
        e.response=(pid inside {10,14})?pid:0;
        if(e.response) return;
      end
    end else begin
      n=e.bytes.size()>shape.mps?shape.mps:e.bytes.size();
      out_q=e.bytes[0:n-1];
      host_transaction(1,e.addr,e.ep,e.toggle,out_q,pid);
      e.response=(pid inside {2,10,14})?pid:0;
      if(e.response==2) begin
        e.toggle=!e.toggle;
        if(n==e.bytes.size()) begin e.bytes.delete(); return; end
        e.bytes=e.bytes[n:$];
      end else if(e.response) return;
    end
  end
  if(!e.response) e.missed++;
endtask

task automatic periodic_visit(inout periodic_ep schedule[$],input longint unsigned frame,input int unsigned ticks_per_slot,
                              ref int unsigned ticks,input bit send_sof=1);
  int unsigned slot_number,rc;
  logic [31:0] info[$];
  slot_number=high_speed?frame/8:frame;
  if(send_sof) host_packet(5,0,0,slot_number%2048,{});
  foreach(schedule[j]) begin
    bulk_key_t key;
    key={schedule[j].addr[6:0],schedule[j].ep[3:0],schedule[j].read_dir};
    if(!schedule[j].period) continue;
    if(frame%schedule[j].period!=schedule[j].phase) continue;
    if(!schedule[j].iso && high_speed && interrupt_shapes.exists(key)) begin
      interrupt_slot(schedule[j],interrupt_shapes[key],ticks_per_slot,ticks);
      continue;
    end
    if(schedule[j].iso && high_speed && iso_shapes.exists(key)) begin
      iso_shape_t shape;
      longint unsigned cost;
      shape=iso_shapes[key];
      cost=shape.transactions*transaction_cost(shape.mps);
      if(schedule[j].cost_ticks>cost) cost=schedule[j].cost_ticks;
      if(ticks+cost>ticks_per_slot) begin schedule[j].missed++; continue; end
      iso_service(schedule[j],shape);
      if(!schedule[j].response) schedule[j].missed++;
      continue;
    end
    if(64'(ticks)+(schedule[j].cost_ticks?schedule[j].cost_ticks:
          transaction_cost(schedule[j].read_dir?(high_speed?1024:1023):schedule[j].bytes.size()))
          >ticks_per_slot) begin schedule[j].missed++; continue; end
    if(schedule[j].iso) begin
      host_packet(schedule[j].read_dir?9:1,schedule[j].addr,schedule[j].ep,0,{});
      if(schedule[j].read_dir) begin
        capture_frame(schedule[j].bytes,info,rc);
        schedule[j].response=rc||!info.size()?0:info[0];
      end else begin host_packet(3,0,0,0,schedule[j].bytes); schedule[j].response=3; end
    end else begin
      host_transaction(schedule[j].read_dir?9:1,schedule[j].addr,schedule[j].ep,
        schedule[j].toggle,schedule[j].bytes,schedule[j].response);
      if(schedule[j].read_dir ? (schedule[j].response inside {3,11}) :
         (schedule[j].response==2 || (high_speed && schedule[j].response==6))) schedule[j].toggle=!schedule[j].toggle;
    end
  end
endtask
task automatic run_periodic(inout periodic_ep schedule[$],input int unsigned frames,ticks_per_slot);
  int unsigned ticks;
  for(int frame=0;frame<frames;frame++) begin
    ticks=0;
    fork
      begin
        repeat(ticks_per_slot) begin tick(); ticks++; end
      end
      begin
        periodic_visit(schedule,frame,ticks_per_slot,ticks);
      end
    join
  end
endtask


// Clock units are selected by the harness before entering normal packet traffic.
// Reset probe drives SE0 through the harness at lower strength than a device chirp.
task automatic host_reset_negotiate(input time reset_time,input bit root_port,
                                    output int unsigned status,input bit emit_recovery=1);
  bit found,done,peer_idle;
  realtime started,k_started,remaining,interval;
  int unsigned pairs;
  status=1;
  if($isunknown({reset_time,root_port}) || reset_time<(root_port?50ms:10ms) ||
     oe!==0 || hs_reset_probe) return;
  if(rst_n!==1) begin status=4; return; end
  clear_host_lpm();
  hs_full_speed_term=0;
  hs_reset_probe=1;
  started=$realtime;
  fork begin
    fork
      begin
        fork begin
          fork
            begin
              do begin
                wait({dp_in,dm_in}===2'b01);
                k_started=$realtime;
                wait({dp_in,dm_in}!==2'b01);
              end while($realtime-k_started<1ms || {dp_in,dm_in}!==2'b00);
              found=1;
            end
            #7ms;
          join_any
          disable fork;
        end join
        if(found) begin
          pairs=$floor((reset_time-($realtime-started)-200us)/100us);
          oe=1;
          repeat(pairs) begin
            {dp_out,dm_out}=2'b01; #50us;
            {dp_out,dm_out}=2'b10; #50us;
          end
          {dp_out,dm_out}=2'b00;
        end
        remaining=reset_time-($realtime-started);
        if(remaining>0.0) #(remaining);
        idle();
        high_speed=found;
        reset_bulk();
        iso_shapes.delete();
        interrupt_shapes.delete();
        #125ns;
        peer_idle={dp_in,dm_in}===(found?2'b00:2'b10);
        interval=found?125us:1ms;
        if(peer_idle && emit_recovery) begin
          for(int i=0;i<(found?80:10);i++) begin
            started=$realtime;
            host_packet(5,0,0,found?i/8:i,{});
            remaining=interval-($realtime-started);
            if(remaining>0.0) #(remaining);
          end
        end
        done=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done || rst_n!==1) begin idle(); high_speed=0; status=4; end
  else status=peer_idle?(found?0:2):3;
endtask

task automatic host_negotiate(input int unsigned min_k,timeout_ticks,chirp_ticks,pairs,
                              output bit success);
  int unsigned low_k;
  success=0; low_k=0; high_speed=0;
  repeat(timeout_ticks) begin
    tick();
    if({dp_in,dm_in}===2'b01) low_k++;
    else begin
      if(low_k>=min_k && pairs>=3) begin
        oe=1;
        repeat(pairs) begin
          dp_out=0; dm_out=1; repeat(chirp_ticks) tick();
          dp_out=1; dm_out=0; repeat(chirp_ticks) tick();
        end
        dp_out=0; dm_out=0; oe=0; success=1; high_speed=1;
        return;
      end
      low_k=0;
    end
  end
endtask


task automatic split_token(input bit[6:0] hub,port_no,input bit complete,s,e,input bit[1:0] et);
  bit [18:0] bits;
  bit [7:0] pid;
  bit [4:0] crc;
  bit mix;
  if(!high_speed || !hub || !port_no) $fatal(1,"Invalid HS split route");
  bits={et,e,s,port_no,complete,hub}; pid=8'h78; crc=31;
  oe=1; dp_out=1; dm_out=0; ones=0;
  repeat(31) emit_bit(0); emit_bit(1);
  for(int i=0;i<8;i++) emit_bit(pid[i]);
  for(int i=0;i<19;i++) begin
    mix=crc[0]^bits[i]; crc>>=1; if(mix) crc^=5'h14;
    emit_bit(bits[i]);
  end
  for(int i=0;i<5;i++) emit_bit(!crc[i]);
  finish_packet(0); repeat(2) tick();
endtask
// One scheduled control/bulk split phase. Return NYET to the scheduler.
task automatic split_phase(input bit[6:0] hub,port_no,addr,input bit[3:0] ep,token,
    input bit complete,bulk,slow,toggle,inout logic[31:0] payload[$],output int unsigned pid);
  logic [31:0] info[$],received[$];
  int unsigned rc;
  pid=0;
  if(!(token inside {1,9,13}) || (bulk && (slow || token==13))) return;
  split_token(hub,port_no,complete,slow,0,bulk?2:0);
  if(!complete && token!=9) begin
    host_packet(token,addr,ep,0,{});
    host_emit(toggle?11:3,0,0,0,payload);
  end else host_emit(token,addr,ep,0,{});
  capture_frame(received,info,rc);
  if(rc || !info.size()) return;
  pid=info[0];
  if(complete && token==9 && pid==(toggle?11:3)) payload=received;
endtask
task automatic class_request(input int unsigned addr,mps,input bit[15:0] iface,value,length,
    input byte unsigned request,input bit rd,inout logic[31:0] data[$],output bit ok);
  control_request(addr,{length,iface,value,request,rd?8'ha1:8'h21},mps,data,ok);
endtask
task automatic hid_get_report(input int unsigned addr,mps,input bit[15:0] iface,length,
    input byte unsigned kind,id,output logic[31:0] data[$],output bit ok);
  class_request(addr,mps,iface,{kind,id},length,1,1,data,ok);
endtask
task automatic cdc_line_coding(input int unsigned addr,mps,input bit[15:0] iface,
    input int unsigned baud,input byte unsigned stops,parity,width,output bit ok);
  logic [31:0] data[$];
  for(int i=0;i<4;i++) data.push_back(baud[8*i+:8]);
  data.push_back(stops); data.push_back(parity); data.push_back(width);
  class_request(addr,mps,iface,0,7,'h20,0,data,ok);
endtask


// Call at the beginning of the allocated start microframe. One reference tick per HS bit.
task automatic periodic_split(input bit[6:0] hub,port_no,addr,input bit[3:0] ep,
    input bit iso,rd,slow,toggle,input int unsigned slot_ticks,complete_slots,
    inout logic[31:0] payload[$],output int unsigned result);
  logic [31:0] chunk[$],info[$],assembled[$];
  int unsigned elapsed,rc,offset,limit,pid;
  bit done;
  result=0; elapsed=0; offset=0;
  if(!high_speed || !slot_ticks || !hub || !port_no || (slow && iso) ||
     (!rd && payload.size()>(iso?1023:slow?8:64)) ||
     ((!iso || rd) && (!complete_slots || complete_slots>8))) return;
  limit=iso && !rd?6:2+complete_slots;
  fork begin
    fork
      begin
        repeat(limit*slot_ticks) begin tick(); elapsed++; end
      end
      begin
        if(iso && !rd) begin
          do begin
            int n;
            n=payload.size()-offset; if(n>188) n=188;
            chunk.delete();
            for(int i=0;i<n;i++) chunk.push_back(payload[offset+i]);
            split_token(hub,port_no,0,offset==0,offset+n==payload.size(),1);
            host_packet(1,addr,ep,0,{}); host_packet(3,0,0,0,chunk);
            offset+=n;
            if(offset<payload.size()) wait(elapsed>=(offset/188)*slot_ticks);
          end while(offset<payload.size());
          result=3;
        end else begin
          split_token(hub,port_no,0,slow,0,iso?1:3);
          host_packet(rd?9:1,addr,ep,0,{});
          if(!rd) host_packet(toggle?11:3,0,0,0,payload);
          for(int j=0;j<complete_slots;j++) begin
            if(elapsed>=(3+j)*slot_ticks) begin result=0; break; end
            wait(elapsed>=(2+j)*slot_ticks);
            split_token(hub,port_no,1,slow,0,iso?1:3);
            host_emit(rd?9:1,addr,ep,0,{});
            capture_frame(chunk,info,rc);
            if(rc || !info.size()) begin result=0; break; end
            pid=info[0]; result=pid;
            if(pid==6) continue;
            if(!rd || !(pid inside {3,11,15})) break;
            if(!iso && pid!=(toggle?11:3)) begin result=0; break; end
            if(iso && (pid==11 || chunk.size()>188 || assembled.size()+chunk.size()>1023)) begin
              result=0; break;
            end
            foreach(chunk[k]) assembled.push_back(chunk[k]);
            if(iso && pid==15) continue;
            payload=assembled; break;
          end
        end
        done=1;
      end
    join_any
    disable fork;
  end join
  if(!done) begin oe=0; result=0; end
endtask


// One exclusive bus scheduler. Reserve each split chain, including its retries,
// before issuing the first token. An unoccupied microframe still receives SOF.
typedef usb20_service_types::reservation_t reservation_t;
// The preview and live scheduler share validation and descriptor priority.
typedef int split_slots_t[];
typedef int split_starts_t[$];
function automatic int split_span(input reservation_t e);
  if(!e.period || e.phase>=e.period || !e.hub || !e.port_no || (e.iso && e.slow)) return 0;
  if(e.iso && !e.rd) begin
    if(e.payload.size()>1023) return 0;
    return e.payload.size() ? (e.payload.size()+187)/188 : 1;
  end
  if(!e.attempts || e.attempts>8 || (!e.rd && e.payload.size()>(e.slow?8:64))) return 0;
  return 2+e.attempts;
endfunction

function automatic int place_splits(input int id,span,input bit iso_out,
    input int unsigned first_frame,period,phase,input bit strict_fit,
    ref split_slots_t owner,step,ref split_starts_t starts);
  longint unsigned f;
  int misses;
  starts.delete();
  misses=0;
  f=(longint'(phase)+longint'(period)-(first_frame%period))%period;
  for(;f<owner.size()/8;f+=period) begin
    int base,last,start;
    base=8*f;
    last=iso_out ? base+6-span : base+5;
    for(start=base;start<=last && start+span<=owner.size();start++) begin
      bit available;
      available=1;
      for(int k=0;k<span;k++) if(owner[start+k]) available=0;
      if(available) break;
    end
    if(start>last || start+span>owner.size()) begin
      misses++;
      if(strict_fit) return misses;
      continue;
    end
    starts.push_back(start);
    for(int k=0;k<span;k++) begin owner[start+k]=id+1; step[start+k]=k; end
  end
  return misses;
endfunction

// Zero-time planning. Only commit phase changes after all reservations fit.
task automatic plan_splits(inout reservation_t entries[$],input bit movable[$],
    input int unsigned frames,first_frame,search_limit,
    output int slot_owner[$],slot_step[$],output longint unsigned visited,output int status);
  split_slots_t owner,step;
  split_starts_t starts[];
  int span[],i,n;
  int unsigned trial[],chosen[];
  slot_owner.delete(); slot_step.delete(); visited=0; status=1;
  n=entries.size();
  if(!frames || frames>65536 || movable.size()!=n) return;
  owner=new[8*frames]; step=new[8*frames]; starts=new[n];
  span=new[n]; trial=new[n]; chosen=new[n];
  foreach(entries[j]) begin
    span[j]=split_span(entries[j]);
    if(!span[j] || (movable[j] && entries[j].period>frames)) return;
  end
  i=0;
  while(i<n) begin
    int unsigned period;
    period=entries[i].period;
    if(trial[i]>=(movable[i]?period:1)) begin
      trial[i]=0;
      if(!i) begin status=3; return; end
      i--;
    end else begin
      if(search_limit && visited>=search_limit) begin status=4; return; end
      visited++;
      chosen[i]=(longint'(entries[i].phase)+trial[i])%period;
      trial[i]++;
      if(!place_splits(i,span[i],entries[i].iso && !entries[i].rd,first_frame,
                       period,chosen[i],1,owner,step,starts[i])) begin
        i++;
        continue;
      end
    end
    // Undo this choice, including reservations before a late collision.
    for(int j=0;j<starts[i].size();j++) begin
      for(int k=0;k<span[i];k++) begin
        owner[starts[i][j]+k]=0;
        step[starts[i][j]+k]=0;
      end
    end
    starts[i].delete();
  end
  foreach(entries[j]) entries[j].phase=chosen[j];
  foreach(owner[m]) begin
    slot_owner.push_back(owner[m]-1);
    slot_step.push_back(owner[m]?step[m]:-1);
  end
  status=0;
endtask

// Exclusive split chains share one fragment buffer across consecutive slots.
task automatic split_visit(inout reservation_t entries[$],input int i,k,
    inout bit finished[],inout logic [31:0] collected[$]);
  int unsigned rc;
  if(i>=0) begin
    reservation_t e;
    logic [31:0] chunk[$],info[$];
    e=entries[i];
    if(!k) begin finished[i]=0; collected.delete(); entries[i].result=0; end
    if(e.iso && !e.rd) begin
      int offset;
      offset=188*k;
      for(int j=offset;j<offset+188 && j<e.payload.size();j++) chunk.push_back(e.payload[j]);
      split_token(e.hub,e.port_no,0,!k,offset+chunk.size()==e.payload.size(),1);
      host_packet(1,e.addr,e.ep,0,{}); host_packet(3,0,0,0,chunk);
      entries[i].result=3;
    end else if(!k) begin
      split_token(e.hub,e.port_no,0,e.slow,0,e.iso?1:3);
      host_packet(e.rd?9:1,e.addr,e.ep,0,{});
      if(!e.rd) host_packet(e.toggle?11:3,0,0,0,e.payload);
    end else if(k>=2 && !finished[i]) begin
      int pid;
      split_token(e.hub,e.port_no,1,e.slow,0,e.iso?1:3);
      host_emit(e.rd?9:1,e.addr,e.ep,0,{});
      capture_frame(chunk,info,rc);
      pid=rc || !info.size()?0:info[0];
      finished[i]=pid!=6;
      if(e.rd && e.iso && (pid inside {3,15})) begin
        if(chunk.size()>188 || collected.size()+chunk.size()>1023) pid=0;
        else begin
          foreach(chunk[j]) collected.push_back(chunk[j]);
          if(pid==15) finished[i]=0;
          else entries[i].payload=collected;
        end
      end else if(!e.iso && ((e.rd && pid==(e.toggle?11:3)) || (!e.rd && pid==2))) begin
        if(e.rd) entries[i].payload=chunk;
        entries[i].toggle=!e.toggle;
      end
      entries[i].result=pid;
      if(!finished[i] && k==e.attempts+1) entries[i].missed++;
    end
  end
endtask

task automatic split_calendar(inout reservation_t entries[$],input int unsigned frames,
    input int unsigned first_frame,slot_ticks,output int status);
  int owner[],step[],reserved;
  bit finished[];
  logic [31:0] collected[$];
  int unsigned ticks;
  bit done;
  status=1;
  if(!frames || !slot_ticks || !high_speed || frames>65536) return;
  reserved=frames*8; owner=new[reserved]; step=new[reserved]; finished=new[entries.size()];
  foreach(entries[i]) if(!split_span(entries[i])) return;
  foreach(entries[i]) begin
    split_starts_t starts;
    entries[i].missed+=place_splits(i,split_span(entries[i]),entries[i].iso && !entries[i].rd,
      first_frame,entries[i].period,entries[i].phase,0,owner,step,starts);
  end
  status=0;
  for(int m=0;m<reserved;m++) begin
    int i,k;
    i=owner[m]-1; k=step[m]; ticks=0; done=0;
    fork begin
      fork
        repeat(slot_ticks) begin tick(); ticks++; end
        begin
          host_packet(5,0,0,(first_frame+m/8)%2048,{});
          split_visit(entries,i,k,finished,collected);
          done=1;
          wait(ticks>=slot_ticks);
        end
      join_any
      disable fork;
    end join
    if(!done) begin oe=0; status=2; return; end
  end
endtask


// IN uses requested as capacity. OUT uses the actual queue length.
// A failed OUT preserves its original data. completed counts accepted bytes.
task automatic bulk_transfer(input bit rd,input bit [6:0] addr,input bit [3:0] ep,
    input int unsigned mps,requested,input bit append_zlp,
    input int unsigned retries,backoff_ticks,inout logic [31:0] data[$],
    output int unsigned completed,packets,status,output bit next_toggle,
    output logic [31:0] history[$]);
  bulk_key_t key;
  logic [31:0] chunk[$],info[$];
  bit toggle,probe,need_zero;
  int unsigned n,failed,pid,rc;
  key={addr,ep,rd};
  toggle=bulk_toggle.exists(key)?bulk_toggle[key]:0;
  probe=high_speed && !rd && bulk_ping.exists(key) && bulk_ping[key];
  next_toggle=toggle; history.delete(); completed=0; packets=0; status=1;
  if(interfaces.exists(addr) && !interfaces[addr].active.bulk[{rd,ep}]) return;
  if(!ep || (high_speed?mps!=512:!(mps inside {8,16,32,64})) || (rd && append_zlp)) return;
  if(rd) data.delete();
  else foreach(data[i]) if($isunknown(data[i][7:0]) || data[i][31:8]!==0) return;
  need_zero=!rd && (!data.size() || (append_zlp && data.size()%mps==0));
  failed=0; status=0;
  while(rd?(completed<requested || !packets):(completed<data.size() || need_zero)) begin
    if(probe) begin
      chunk.delete();
      host_transaction(4,addr,ep,0,chunk,pid);
      history.push_back({8'd4,24'(pid)});
      if(pid==14) begin status=2; return; end
      if(pid==2) begin bulk_ping.delete(key); probe=0; end
      else begin
        if(failed>=retries) begin status=3; return; end
        failed++; repeat(backoff_ticks) tick(); continue;
      end
    end
    chunk.delete();
    if(rd) begin
      host_emit(9,addr,ep,0,{});
      capture_frame(chunk,info,rc);
      pid=(!rc && info.size())?info[0]:0;
      if(pid inside {3,11}) begin
        if(chunk.size()>mps) begin
          history.push_back({8'd9,24'(pid)});
          repeat(2) tick();
          status=5; return;
        end
        repeat(2) tick(); host_packet(2,0,0,0,{});
      end
    end else begin
      n=data.size()-completed;
      if(n>mps) n=mps;
      for(int i=0;i<n;i++) chunk.push_back(data[completed+i]);
      host_transaction(1,addr,ep,toggle,chunk,pid);
    end
    if(rd && !(pid inside {3,11})) repeat(2) tick();
    history.push_back({rd?8'd9:8'd1,24'(pid)});
    if(pid==14) begin status=2; return; end
    if(rd?(pid==(toggle?11:3)):(pid==2 || (high_speed && pid==6))) begin
      failed=0; packets++; toggle=!toggle; bulk_toggle[key]=toggle; next_toggle=toggle;
      if(rd) begin
        n=requested-completed;
        foreach(chunk[i]) if(data.size()<requested) data.push_back(chunk[i]);
        completed=data.size();
        if(chunk.size()>n) begin
          status=5; return;
        end
        if(chunk.size()<mps) return;
      end else begin
        completed+=n;
        if(!n) need_zero=0;
        if(pid==6) begin probe=1; bulk_ping[key]=1; end
      end
    end else begin
      // Duplicate IN was ACKed but must not be delivered twice.
      if(!rd && high_speed && pid==10) begin probe=1; bulk_ping[key]=1; end
      if(failed>=retries) begin status=3; return; end
      failed++; repeat(backoff_ticks) tick();
    end
  end
endtask

task automatic endpoint_halt(input bit [6:0] addr,input bit [3:0] ep,input bit rd,set_halt,
    output bit ok);
  logic [31:0] unused[$];
  bit [63:0] setup;
  ok=0;
  if(!ep) return;
  setup={16'b0,8'b0,rd,3'b0,ep,16'b0,set_halt?8'd3:8'd1,8'h02};
  control_request(addr,setup,high_speed?64:8,unused,ok);
endtask


task automatic endpoint_status(input bit [6:0] addr,input bit [3:0] ep,
    input bit rd,output bit halted,ok);
  logic [31:0] bytes[$];
  bit [63:0] setup;
  ok=0; halted=0;
  if(!ep) return;
  setup={16'd2,8'b0,rd,3'b0,ep,16'b0,16'h0082};
  control_request(addr,setup,high_speed?64:8,bytes,ok);
  if(!ok || bytes.size()!=2 || $isunknown(bytes[0][0])) begin ok=0; return; end
  halted=bytes[0][0];
endtask


// Serialize one FS DATA0 packet without stopping the bit clock between
// high-speed fragments. Poison CRC on starvation instead of a valid short OUT.
task automatic emit_iso_stream(input usb20_service_types::iso_pipe pipe);
  bit [15:0] crc;
  bit [7:0] pid,octet;
  bit mix;
  crc='1; pid=8'hc3;
  oe=1; dp_out=1; dm_out=0; ones=0;
  repeat(7) emit_bit(0); emit_bit(1);
  for(int j=0;j<8;j++) emit_bit(pid[j]);
  while(!pipe.failed) begin
    if(pipe.consumed==pipe.octets.size()) begin
      if(!pipe.sealed) pipe.failed=1;
      break;
    end
    octet=pipe.octets[pipe.consumed]; pipe.consumed++;
    for(int j=0;j<8;j++) begin
      mix=crc[0]^octet[j]; crc>>=1;
      if(mix) crc^=16'ha001;
      emit_bit(octet[j]);
    end
  end
  if(pipe.failed) crc[0]=!crc[0];
  for(int j=0;j<16;j++) emit_bit(!crc[j]);
  finish_packet(0);
endtask

task automatic select_interface(input bit [6:0] addr,input byte unsigned number,setting,
    input int unsigned mps,output int unsigned status);
  bit ok;
  logic [31:0] data[$];
  status=1;
  if(!addr || !(mps inside {8,16,32,64}) || !interfaces.exists(addr)) return;
  if(!interfaces[addr].supports(number,setting)) return;
  control_request(addr,{24'b0,number,8'b0,setting,16'h0b01},mps,data,ok);
  status=ok?0:2;
endtask

task automatic get_interface(input bit [6:0] addr,input byte unsigned number,
    input int unsigned mps,output byte unsigned setting,output int unsigned status);
  bit ok;
  logic [31:0] data[$];
  status=1; setting=0;
  if(!addr || !(mps inside {8,16,32,64})) return;
  control_request(addr,{16'd1,8'b0,number,32'h0000_0a81},mps,data,ok);
  status=2;
  if(!ok || data.size()!=1 || $isunknown(data[0]) || data[0]>255) return;
  setting=data[0]; status=0;
endtask


task automatic get_synch_frame(input bit [6:0] addr,input byte unsigned endpoint_address,
    input int unsigned mps,output bit [10:0] frame,output int unsigned status);
  bit ok;
  logic [31:0] data[$];
  status=1; frame=0;
  if(!addr || fs_low_speed_active || endpoint_address[6:4]!=0 || !endpoint_address[3:0] ||
     (high_speed?mps!=64:!(mps inside {8,16,32,64}))) return;
  control_request(addr,{16'd2,8'b0,endpoint_address,32'h0000_0c82},mps,data,ok);
  status=2;
  if(!ok || data.size()!=2 || $isunknown({data[0],data[1]}) ||
     data[0]>255 || data[1]>7) return;
  frame={data[1][2:0],data[0][7:0]};
  status=0;
endtask

// Select by bConfigurationValue. Zero returns the device to Address state.
task automatic select_configuration(input bit [6:0] addr,input byte unsigned value,
  input int unsigned mps,output int unsigned status);
  logic [31:0] data[$];
  bit ok;
  status=1;
  if(!addr || !(mps inside {8,16,32,64}) || !interfaces.exists(addr)) return;
  if(value && !interfaces[addr].loaded.exists(value)) return;
  control_request(addr,{32'b0,8'b0,value,16'h0900},mps,data,ok);
  status=2;
  if(!ok) return;
  control_request(addr,64'h0001_0000_0000_0880,mps,data,ok);
  status=4;
  if(!ok || data.size()!=1 || data[0]!=={24'b0,value}) return;
  status=0;
endtask

// Read one descriptor set without mutating the active host map.
task automatic read_configuration_set(input bit [6:0] addr,input int unsigned mps,
    input byte unsigned descriptor_type,count,input usb20_service_types::interface_map staged,
    output logic [31:0] descriptors[$],output int unsigned lengths[$],
    output byte unsigned values[$],output int unsigned status);
  logic [31:0] header[$],body_q[$];
  int unsigned n;
  bit ok;
  descriptors.delete(); lengths.delete(); values.delete();
  for(int idx=0;idx<count;idx++) begin
    status=2;
    control_request(addr,{32'h0009_0000,descriptor_type,idx[7:0],16'h0680},mps,header,ok);
    if(!ok) return;
    status=3;
    if(header.size()!=9 || header[0]!==9 || header[1]!==32'(descriptor_type)) return;
    foreach(header[i]) if($isunknown(header[i]) || header[i]>255) return;
    n=header[2]+256*header[3];
    if(n<9 || !header[5] || staged.loaded.exists(header[5])) return;
    status=2;
    control_request(addr,{n[15:0],16'b0,descriptor_type,idx[7:0],16'h0680},mps,body_q,ok);
    if(!ok) return;
    status=3;
    if(body_q.size()!=n) return;
    foreach(header[i]) if(body_q[i]!==header[i]) return;
    // Types 2 and 7 use the same descriptor body grammar.
    body_q[1]=2;
    if(!staged.install(body_q)) return;
    body_q[1]=descriptor_type;
    foreach(body_q[i]) descriptors.push_back(body_q[i]);
    lengths.push_back(n);
    values.push_back(header[5]);
  end
  status=0;
endtask

task automatic discover_lpm_capability(input bit [6:0] addr,input int unsigned mps,
    output usb20_chk_pkg::lpm_capability_t capability,output logic [31:0] bos[$],
    output int unsigned status);
  usb20_chk_pkg::lpm_capability_t parsed;
  logic [31:0] device[$],header[$],body_q[$];
  bit ok;
  bit [15:0] version,total;
  capability='0; bos.delete(); status=1;
  if(rst_n!==1 || !addr || fs_low_speed_active || !(mps inside {8,16,32,64}) ||
     (high_speed && mps!=64)) return;
  status=2;
  control_request(addr,64'h0008_0000_0100_0680,mps,device,ok);
  if(!ok) return;
  status=3;
  if(device.size()!=8) return;
  foreach(device[i]) if($isunknown(device[i]) || device[i]>255) return;
  if(device[0]!=18 || device[1]!=1 || device[7]!=mps) return;
  version={device[3][7:0],device[2][7:0]};
  capability.bcd_usb=version;
  if(version<16'h0201) begin status=0; return; end

  status=2;
  control_request(addr,64'h0005_0000_0f00_0680,mps,header,ok);
  if(!ok) return;
  status=3;
  if(header.size()!=5) return;
  foreach(header[i]) if($isunknown(header[i]) || header[i]>255) return;
  total={header[3][7:0],header[2][7:0]};
  if(header[0]!=5 || header[1]!=8'h0f || total<5) return;
  status=2;
  control_request(addr,{total,16'b0,16'h0f00,16'h0680},mps,body_q,ok);
  if(!ok) return;
  status=3;
  if(body_q.size()!=int'(total)) return;
  foreach(header[i]) if(body_q[i]!==header[i]) return;
  if(!usb20_chk_pkg::decode_lpm_bos(body_q,parsed)) return;
  parsed.bcd_usb=version;
  capability=parsed; bos=body_q; status=0;
endtask

task automatic discover_other_speed(input bit [6:0] addr,input int unsigned mps,
    output logic [31:0] qualifier[$],descriptors[$],output int unsigned lengths[$],
    output byte unsigned values[$],output int unsigned status);
  usb20_service_types::interface_map staged=new();
  bit ok;
  qualifier.delete(); descriptors.delete(); lengths.delete(); values.delete();
  status=1;
  if(!addr || !(mps inside {8,16,32,64}) || (high_speed && mps!=64)) return;
  status=2;
  control_request(addr,64'h000a_0000_0600_0680,mps,qualifier,ok);
  if(!ok) return;
  status=3;
  if(qualifier.size()!=10) return;
  foreach(qualifier[i]) if($isunknown(qualifier[i]) || qualifier[i]>255) return;
  if(qualifier[0]!=10 || qualifier[1]!=6 || {qualifier[3][7:0],qualifier[2][7:0]}<16'h0200 ||
     qualifier[9]!=0 || !qualifier[8] ||
     !(qualifier[7] inside {8,16,32,64}) || (!high_speed && qualifier[7]!=64)) return;
  read_configuration_set(addr,mps,7,qualifier[8][7:0],staged,
                         descriptors,lengths,values,status);
endtask

// lengths and values use descriptor indices. Append only complete configurations.
task automatic enumerate_configurations(input bit [6:0] new_addr,input int unsigned recovery_ticks,
  input byte unsigned select_value,input bit select_first,
  output logic [31:0] device_desc[$],descriptors[$],output int unsigned lengths[$],
  output byte unsigned values[$],output int unsigned status);
  usb20_service_types::interface_map staged=new();
  logic [31:0] prefix_q[$],body_q[$];
  bit ok;
  int unsigned mps;
  device_desc.delete(); descriptors.delete(); lengths.delete(); values.delete();
  status=1;
  if(!new_addr || (select_first && select_value)) return;
  control_request(0,64'h0008_0000_0100_0680,8,prefix_q,ok);
  status=2;
  if(!ok) return;
  status=3;
  if(prefix_q.size()!=8 || prefix_q[0]!==18 || prefix_q[1]!==1) return;
  foreach(prefix_q[i]) if($isunknown(prefix_q[i]) || prefix_q[i]>255) return;
  mps=prefix_q[7];
  if(!(mps inside {8,16,32,64})) return;
  status=2;
  control_request(0,{32'b0,9'b0,new_addr,16'h0500},mps,body_q,ok);
  if(!ok) return;
  reset_bulk_device(new_addr);
  interfaces[new_addr]=new();
  repeat(recovery_ticks) tick();
  control_request(new_addr,64'h0012_0000_0100_0680,mps,device_desc,ok);
  if(!ok) return;
  status=3;
  if(device_desc.size()!=18 || !device_desc[17]) return;
  foreach(device_desc[i]) if($isunknown(device_desc[i]) || device_desc[i]>255) return;
  foreach(prefix_q[i]) if(device_desc[i]!==prefix_q[i]) return;
  read_configuration_set(new_addr,mps,2,device_desc[17][7:0],staged,
                         descriptors,lengths,values,status);
  if(status) return;
  interfaces[new_addr]=staged;
  if(select_first || select_value)
    select_configuration(new_addr,select_first ? values[0] : select_value,mps,status);
endtask

// One pending transfer per directed pipe. Retry at the next round so a
// NAKed endpoint cannot monopolize the link. Reuse the managed toggle table.
task automatic dispatch_link(input bit use_hub,share_slots,input int unsigned first_frame,
    inout reservation_t entries[$],output int unsigned overrun_slot,input bit calendar,inout periodic_ep schedule[$],
    input int unsigned frames,ticks_per_slot,output int unsigned slots_used[$],
    input bit [6:0] addresses[$],input bit [3:0] endpoints[$],
    input bit reads[$],input int unsigned sizes[$],lengths[$],input bit zlps[$],
    input int unsigned retries,backoff_ticks,inout logic [31:0] bytes[$],
    output int unsigned completed[$],packets[$],codes[$],output bit toggles[$],
    output int unsigned owners[$],output logic [31:0] history[$],output int unsigned status);
  bit seen[bulk_key_t],pending[$],zero[$];
  int unsigned offsets[$],failed[$];
  int unsigned count,remaining;
  longint unsigned total,attempt_limit;
  int unsigned slot,cursor,ticks;
  int route_of[],route_step[];
  bit finished[];
  logic [31:0] collected[$];
  overrun_slot='1;
  slots_used.delete(); slot=0; cursor=0;
  completed.delete(); packets.delete(); codes.delete(); toggles.delete();
  owners.delete(); history.delete(); status=1;
  count=addresses.size(); total=0; attempt_limit=0;
  if((!count && !use_hub) || endpoints.size()!=count || reads.size()!=count ||
     sizes.size()!=count || lengths.size()!=count || zlps.size()!=count) return;
  if(use_hub) begin
    if(!calendar || !high_speed || !frames || frames>524288 || frames%8 ||
       !ticks_per_slot || !entries.size()) return;
    route_of=new[frames]; route_step=new[frames]; finished=new[entries.size()];
    foreach(entries[j]) begin
      bulk_key_t key;
      split_starts_t starts;
      key={entries[j].addr,entries[j].ep,entries[j].rd};
      if(!entries[j].ep || seen.exists(key) || !split_span(entries[j])) return;
      seen[key]=1;
      if(place_splits(j,split_span(entries[j]),entries[j].iso && !entries[j].rd,
         first_frame,entries[j].period,entries[j].phase,1,route_of,route_step,starts)) begin
        status=101; return;
      end
    end
  end
  if(calendar) begin
    if(!frames || !ticks_per_slot) return;
    foreach(schedule[j]) begin
      bulk_key_t key;
      if(schedule[j].addr>127 || !schedule[j].ep || schedule[j].ep>15 ||
         !schedule[j].period || schedule[j].phase>=schedule[j].period) return;
      key={schedule[j].addr[6:0],schedule[j].ep[3:0],schedule[j].read_dir};
      if(seen.exists(key)) return;
      seen[key]=1;
    end
  end
  foreach(addresses[i]) begin
    bulk_key_t key;
    int unsigned slots;
    key={addresses[i],endpoints[i],reads[i]};
    if(seen.exists(key) || !endpoints[i] || (reads[i] && zlps[i]) ||
       (high_speed?sizes[i]!=512:!(sizes[i] inside {8,16,32,64}))) return;
    if(interfaces.exists(addresses[i]) &&
       !interfaces[addresses[i]].active.bulk[{reads[i],endpoints[i]}]) return;
    seen[key]=1; offsets.push_back(total); total+=lengths[i];
    if(total>bytes.size()) return;
    if(!reads[i]) for(int j=0;j<lengths[i];j++) begin
      if($isunknown(bytes[offsets[i]+j][7:0]) || bytes[offsets[i]+j][31:8]!==0) return;
    end
    zero.push_back(!lengths[i] || (zlps[i] && lengths[i]%sizes[i]==0));
    slots=(lengths[i]+sizes[i]-1)/sizes[i]+zero[i];
    // An HS OUT attempt may also emit a PING.
    attempt_limit+=64'(slots)*(64'(retries)+1)*((high_speed && !reads[i])?2:1);
    if(attempt_limit>32'h7fffffff) return;
  end
  if(total!=bytes.size()) return;
  remaining=count; status=0;
  repeat(count) begin
    completed.push_back(0); packets.push_back(0); codes.push_back(0);
    toggles.push_back(0); pending.push_back(1); failed.push_back(0);
  end
  while(calendar ? slot<frames : remaining!=0) begin
    bit retry_due,slot_done,allow_direct;
    longint unsigned absolute_slot;
    int unsigned first;
    slot_done=0; allow_direct=1;
    absolute_slot=64'(first_frame)*8+slot;
    retry_due=0; ticks=0; first=cursor;
    fork begin
      fork
        begin
          if(calendar) repeat(ticks_per_slot) begin tick(); ticks++; end
          if(!use_hub) wait(slot_done);
        end
        begin
          if(use_hub) begin
            host_packet(5,0,0,(absolute_slot/8)%2048,{});
            if(route_of[slot]) begin
              split_visit(entries,route_of[slot]-1,route_step[slot],finished,collected);
              allow_direct=share_slots;
            end
          end
          if(calendar && allow_direct)
            periodic_visit(schedule,absolute_slot,ticks_per_slot,ticks,!use_hub);
          else if(use_hub) foreach(schedule[j])
            if(absolute_slot%schedule[j].period==schedule[j].phase) schedule[j].missed++;
          for(int unsigned k=0;k<count && allow_direct;k++) begin
            int unsigned i;
            logic [31:0] data_q[$],events[$];
            int unsigned n,done,accepted,rc;
            bit next_toggle;
            longint unsigned cost;
            i=(first+k)%count;
            if(!pending[i]) continue;
            cost=transaction_cost(sizes[i]);
            if(high_speed && !reads[i]) cost+=transaction_cost(0);
            if(calendar && ticks+cost>ticks_per_slot) continue;
            cursor=(i+1)%count;
            n=lengths[i]-completed[i];
            if(n>sizes[i]) n=sizes[i];
            if(!reads[i]) for(int j=0;j<n;j++)
              data_q.push_back(bytes[offsets[i]+completed[i]+j]);
            bulk_transfer(reads[i],addresses[i],endpoints[i],sizes[i],n,0,0,0,
                          data_q,done,accepted,rc,next_toggle,events);
            foreach(events[k]) begin if(calendar) slots_used.push_back(slot); owners.push_back(i); history.push_back(events[k]); end
            toggles[i]=next_toggle;
            if(reads[i]) for(int j=0;j<done;j++)
              bytes[offsets[i]+completed[i]+j]=data_q[j];
            completed[i]+=done; packets[i]+=accepted;
            if(rc==3 && failed[i]<retries) begin
              failed[i]++; retry_due=1; continue;
            end
            if(!rc) begin
              failed[i]=0;
              if(!n) zero[i]=0;
              if(!(reads[i] && done<sizes[i]) && (completed[i]<lengths[i] || zero[i])) continue;
            end
            pending[i]=0; remaining--; codes[i]=rc;
            if(rc && !status) status=rc;
          end
          slot_done=1;
          if(calendar) wait(ticks>=ticks_per_slot);
        end
      join_any
      disable fork;
    end join
    if(!slot_done) begin
      oe=0; overrun_slot=slot; status=102;
      foreach(pending[i]) if(pending[i]) codes[i]=102;
      return;
    end
    if(!calendar && retry_due) repeat(backoff_ticks) tick();
    if(calendar) slot++;
  end
  foreach(pending[i]) if(pending[i]) begin
    codes[i]=100;
    if(!status) status=100;
  end
endtask

task automatic bulk_dispatch(input bit calendar,inout periodic_ep schedule[$],
    input int unsigned frames,ticks_per_slot,output int unsigned slots_used[$],
    input bit [6:0] addresses[$],input bit [3:0] endpoints[$],
    input bit reads[$],input int unsigned sizes[$],lengths[$],input bit zlps[$],
    input int unsigned retries,backoff_ticks,inout logic [31:0] bytes[$],
    output int unsigned completed[$],packets[$],codes[$],output bit toggles[$],
    output int unsigned owners[$],output logic [31:0] history[$],output int unsigned status);
  reservation_t unused_routes[$];
  int unsigned ignored_overrun;
  dispatch_link(0,0,0,unused_routes,ignored_overrun,calendar,schedule,frames,ticks_per_slot,
      slots_used,addresses,endpoints,reads,sizes,lengths,zlps,retries,backoff_ticks,bytes,
      completed,packets,codes,toggles,owners,history,status);
endtask

task automatic bulk_round_robin(input bit [6:0] addresses[$],input bit [3:0] endpoints[$],
    input bit reads[$],input int unsigned sizes[$],lengths[$],input bit zlps[$],
    input int unsigned retries,backoff_ticks,inout logic [31:0] bytes[$],
    output int unsigned completed[$],packets[$],codes[$],output bit toggles[$],
    output int unsigned owners[$],output logic [31:0] history[$],output int unsigned status);
  periodic_ep unused[$];
  int unsigned ignored[$];
  bulk_dispatch(0,unused,0,0,ignored,
      addresses,endpoints,reads,sizes,lengths,zlps,retries,backoff_ticks,bytes,
      completed,packets,codes,toggles,owners,history,status);
endtask

task automatic mixed_calendar(inout periodic_ep schedule[$],input int unsigned frames,ticks_per_slot,
    output int unsigned slots_used[$],
    input bit [6:0] addresses[$],input bit [3:0] endpoints[$],
    input bit reads[$],input int unsigned sizes[$],lengths[$],input bit zlps[$],
    input int unsigned retries,inout logic [31:0] bytes[$],
    output int unsigned completed[$],packets[$],codes[$],output bit toggles[$],
    output int unsigned owners[$],output logic [31:0] history[$],output int unsigned status);
  bulk_dispatch(1,schedule,frames,ticks_per_slot,slots_used,
      addresses,endpoints,reads,sizes,lengths,zlps,retries,0,bytes,
      completed,packets,codes,toggles,owners,history,status);
endtask

task automatic hub_calendar(inout reservation_t entries[$],input bit share_slots,
    input int unsigned first_frame,output int unsigned overrun_slot,
    inout periodic_ep schedule[$],input int unsigned frames,ticks_per_slot,
    output int unsigned slots_used[$],
    input bit [6:0] addresses[$],input bit [3:0] endpoints[$],
    input bit reads[$],input int unsigned sizes[$],lengths[$],input bit zlps[$],
    input int unsigned retries,inout logic [31:0] bytes[$],
    output int unsigned completed[$],packets[$],codes[$],output bit toggles[$],
    output int unsigned owners[$],output logic [31:0] history[$],output int unsigned status);
  dispatch_link(1,share_slots,first_frame,entries,overrun_slot,1,schedule,
      frames<=65536 ? frames*8 : 0,ticks_per_slot,slots_used,
      addresses,endpoints,reads,sizes,lengths,zlps,retries,0,bytes,
      completed,packets,codes,toggles,owners,history,status);
endtask


// End L1 resume using the restored packet speed and allow device recovery.
task automatic finish_l1_resume(input time service_latency,
                                input realtime resume_started,input bit wait_for_service);
  realtime remaining;
  host_lpm_service_at=resume_started+service_latency;
  {dp_out,dm_out}=2'b00;
  if(high_speed) begin
    hs_full_speed_term=0;
    #2us;
  end else begin
    #1334ns;
    {dp_out,dm_out}=2'b10;
    #667ns;
  end
  oe=0;
  #10us;
  remaining=host_lpm_service_at-$realtime;
  if(wait_for_service && remaining>0.0) #(remaining);
  tick();
endtask

task automatic drive_l1_resume(input time duration,service_latency=0,
                               input realtime resume_started=-1.0,input bit wait_for_service=1);
  realtime started;
  started=resume_started<0.0?$realtime:resume_started;
  {dp_out,dm_out}=2'b01; oe=1;
  #(duration);
  finish_l1_resume(service_latency,started,wait_for_service);
endtask

// A zero wait starts a host-initiated resume. A nonzero wait reflects a device wake.
task automatic host_lpm_resume(input time wait_time,reflect_time,
    output int unsigned status,input bit wait_for_service=1);
  bit done,detected;
  realtime remaining,wake_started;
  time service_latency;
  done=0; detected=0; status=1;
  if(rst_n!==1) begin status=4; return; end
  if(!host_lpm_in_l1 || oe!==0 || fs_low_speed_active || (high_speed && lpm_low_speed) ||
     $isunknown({wait_time,reflect_time}) ||
     (wait_time && (!host_lpm_accepted.remote_wake ||
                    reflect_time<60us || reflect_time>990us))) return;
  if({dp_in,dm_in}!==2'b10) begin status=2; return; end
  service_latency=host_lpm_besl?usb20_chk_pkg::lpm_besl_latency(host_lpm_accepted.hird):0;

  fork begin
    fork
      begin
        if(wait_time) begin
          fork begin
            fork
              begin
                wait({dp_in,dm_in}!==2'b10);
                if({dp_in,dm_in}===2'b01) begin
                  wake_started=$realtime;
                  fork begin
                    fork
                      begin #2500ns; detected={dp_in,dm_in}===2'b01; end
                      wait({dp_in,dm_in}!==2'b01);
                    join_any
                    disable fork;
                  end join
                end
                status=detected?0:2;
              end
              begin #(wait_time); status=3; end
            join_any
            disable fork;
          end join
          if(!status && detected)
            drive_l1_resume(reflect_time,service_latency,wake_started,wait_for_service);
        end else begin
          remaining=host_lpm_residency_until-$realtime;
          if(remaining>0.0) #(remaining);
          if({dp_in,dm_in}!==2'b10) status=2;
          else begin
            drive_l1_resume(usb20_chk_pkg::lpm_resume_duration(host_lpm_accepted.hird,host_lpm_besl),
                            service_latency,-1.0,wait_for_service);
            status=0;
          end
        end
        if(!status) clear_host_lpm();
        done=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done || rst_n!==1) begin idle(); status=4; end
endtask


// Common host signaling, including the full-speed recovery SOFs.
task automatic fs_drive_resume(input time resume_time,input int unsigned first_frame);
  oe=1; dp_out=0; dm_out=1;
  #(resume_time); tick();
  // Low-speed EOP uses 16 full-speed bit ticks of SE0, then 8 of J.
  dp_out=0; dm_out=0; repeat(16) tick();
  dp_out=1; dm_out=0; repeat(8) tick();
  oe=0;
  for(int f=0;f<10;f++) begin
    realtime started,remaining;
    started=$realtime;
    host_packet(5,0,0,(first_frame+f)%2048,{});
    remaining=1ms-($realtime-started);
    if(remaining>0.0) #(remaining);
  end
endtask


// Direct full-speed, host-initiated suspend and resume.
task automatic fs_suspend_resume(input time quiet_time,resume_time,
    input int unsigned first_frame,output int unsigned status);
  bit quiet,done;
  status=1;
  if(high_speed || oe!==0 || $isunknown({quiet_time,resume_time,first_frame}) ||
     quiet_time<3ms || resume_time<20ms || first_frame>2047) return;
  if(rst_n!==1) begin status=4; return; end
  if({dp_in,dm_in}!==2'b10) begin status=2; return; end
  fork begin
    fork
      begin
        fork begin
          fork
            begin #(quiet_time); repeat(2) tick(); quiet=1; end
            wait({dp_in,dm_in}!==2'b10);
          join_any
          disable fork;
        end join
        if(quiet && {dp_in,dm_in}===2'b10) begin
          fs_drive_resume(resume_time,first_frame);
          status=0;
        end else status=2;
        done=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done) begin idle(); status=4; end
endtask


task automatic hs_drive_resume(input time resume_time,input int unsigned first_frame);
  {dp_out,dm_out}=2'b01; oe=1;
  #(resume_time); repeat(2) tick();
  {dp_out,dm_out}=2'b00; hs_full_speed_term=0;
  // No full-speed J tail. Leave two low-speed bit times for recovery.
  #1334ns; repeat(2) tick(); oe=0;
  for(int m=0;m<80;m++) begin
    realtime started,remaining;
    started=$realtime;
    host_packet(5,0,0,(first_frame+m/8)%2048,{});
    remaining=125us-($realtime-started);
    if(remaining>0.0) #(remaining);
  end
endtask


// Direct high-speed host resume. The selected packet speed stays high.
task automatic hs_suspend_resume(input time quiet_time,resume_time,
    input int unsigned first_frame,output int unsigned status);
  bit seen_j,quiet,done;
  status=1;
  if(!high_speed || oe!==0 || hs_full_speed_term ||
     $isunknown({quiet_time,resume_time,first_frame}) ||
     quiet_time<3125us || resume_time<20ms || first_frame>2047) return;
  if(rst_n!==1) begin status=4; return; end
  if({dp_in,dm_in}!==2'b00) begin status=2; return; end
  fork begin
    fork
      begin
        fork begin
          fork
            begin
              #3ms; hs_full_speed_term=1;
              #(quiet_time-3ms);
              tick();
              quiet=seen_j && {dp_in,dm_in}===2'b10;
            end
            begin
              forever begin
                @(dp_in or dm_in);
                if(!seen_j && {dp_in,dm_in}===2'b10) seen_j=1;
                else if({dp_in,dm_in}!==(seen_j?2'b10:2'b00)) break;
              end
            end
          join_any
          disable fork;
        end join
        if(quiet) begin
          hs_drive_resume(resume_time,first_frame);
          status=0;
        end else status=2;
        hs_full_speed_term=0;
        done=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done || rst_n!==1) begin idle(); status=4; end
endtask


// Arm on a direct high-speed link before the device requests resume.
task automatic hs_wait_remote_wakeup(input time wait_time,resume_time,
    input int unsigned first_frame,output int unsigned status);
  bit detected,done;
  status=1;
  if(!high_speed || oe!==0 || hs_full_speed_term ||
     $isunknown({wait_time,resume_time,first_frame}) ||
     !wait_time || resume_time<20ms || first_frame>2047) return;
  if(rst_n!==1) begin status=4; return; end
  if({dp_in,dm_in}!==2'b00) begin status=2; return; end
  fork begin
    fork
      begin
        fork begin
          fork
            begin #3ms; hs_full_speed_term=1; wait(1'b0); end
            begin
              wait({dp_in,dm_in}!==2'b00);
              if({dp_in,dm_in}===2'b10) begin
                wait({dp_in,dm_in}!==2'b10);
                if({dp_in,dm_in}===2'b01 && hs_full_speed_term) begin
                  fork begin
                    fork
                      begin #2500ns; tick(); detected={dp_in,dm_in}===2'b01; end
                      wait({dp_in,dm_in}!==2'b01);
                    join_any
                    disable fork;
                  end join
                end
              end
              status=detected?0:2;
            end
            begin #(wait_time); status=3; end
          join_any
          disable fork;
        end join
        if(detected) hs_drive_resume(resume_time,first_frame);
        hs_full_speed_term=0;
        done=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done || rst_n!==1) begin idle(); status=4; end
endtask


// Arm before the device starts to drive K on a suspended direct link.
task automatic fs_wait_remote_wakeup(input time wait_time,resume_time,
    input int unsigned first_frame,output int unsigned status);
  bit detected,done;
  status=1;
  if(high_speed || oe!==0 || $isunknown({wait_time,resume_time,first_frame}) ||
     !wait_time || resume_time<20ms || first_frame>2047) return;
  if(rst_n!==1) begin status=4; return; end
  if({dp_in,dm_in}!==2'b10) begin status=2; return; end
  fork begin
    fork
      begin
        fork begin
          fork
            begin
              wait({dp_in,dm_in}!==2'b10);
              if({dp_in,dm_in}===2'b01) begin
                fork begin
                  fork
                    begin repeat(2) tick(); detected={dp_in,dm_in}===2'b01; end
                    wait({dp_in,dm_in}!==2'b01);
                  join_any
                  disable fork;
                end join
              end
              status=detected?0:2;
            end
            begin #(wait_time); status=3; end
          join_any
          disable fork;
        end join
        if(detected) fs_drive_resume(resume_time,first_frame);
        done=1;
      end
      wait(rst_n!==1);
    join_any
    disable fork;
  end join
  if(!done) begin idle(); status=4; end
endtask
