// SPDX-License-Identifier: Apache-2.0
package usb20_service_types;
  timeunit 1ns; timeprecision 1ps;
  typedef enum logic [7:0] {
    TT_CLEAR_BUFFER=8, TT_RESET=9, TT_GET_STATE=10, TT_STOP=11, TT_RECOVER=12
  } tt_action_t;
  typedef struct packed {
    logic [6:0] hub_addr,device_addr,tt_index;
    logic [3:0] endpoint;
    logic [1:0] endpoint_type;
    logic read_dir,shared;
    logic [15:0] snapshot_length;
  } tt_request_t;
  typedef struct packed {
    bit clear_done,stop_done,snapshot_done,reset_done;
  } tt_result_t;

  function automatic bit has_hub_descriptor_layout(input logic [31:0] bytes[$]);
    int unsigned ports;
    if(bytes.size()<9) return 0;
    foreach(bytes[i]) if($isunknown(bytes[i]) || bytes[i]>255) return 0;
    ports=bytes[2];
    return ports inside {[1:127]} && bytes[1]==8'h29 &&
           bytes[0]==bytes.size() && bytes.size()==7+2*(ports/8+1);
  endfunction

  function automatic bit has_string_descriptor_layout(input logic [31:0] bytes[$]);
    if(bytes.size()<2 || bytes.size()>254 || bytes.size()%2) return 0;
    foreach(bytes[i]) if($isunknown(bytes[i]) || bytes[i]>255) return 0;
    return bytes[0]==bytes.size() && bytes[1]==3;
  endfunction

  function automatic bit valid_string_descriptor(input logic [31:0] bytes[$]);
    bit require_low_surrogate;
    if(!has_string_descriptor_layout(bytes)) return 0;
    require_low_surrogate=0;
    for(int i=2;i<bytes.size();i+=2) begin
      logic [15:0] code_unit;
      code_unit={bytes[i+1][7:0],bytes[i][7:0]};
      if(require_low_surrogate) begin
        if(!(code_unit inside {[16'hdc00:16'hdfff]})) return 0;
        require_low_surrogate=0;
      end else begin
        if(code_unit inside {[16'hdc00:16'hdfff]}) return 0;
        require_low_surrogate=code_unit inside {[16'hd800:16'hdbff]};
      end
    end
    return !require_low_surrogate;
  endfunction

  // The producer appends bytes. The consumer advances its own cursor.
  class iso_pipe;
    logic [7:0] octets[$];
    int unsigned consumed;
    bit sealed,failed;
  endclass
typedef struct {
  bit [6:0] hub,port_no,addr;
  bit [3:0] ep;
  bit iso,rd,slow,toggle;
  int unsigned period,phase,attempts,missed,result;
  logic [31:0] payload[$];
} reservation_t;
typedef struct {
  int unsigned addr,ep,period,phase,cost_ticks;
  bit read_dir,iso,toggle;
  logic [31:0] bytes[$];
  int unsigned response,missed;
} periodic_ep;
  // Bits 31:16 represent IN, bits 15:0 represent OUT.
  class interface_map;
    typedef struct packed {bit [31:0] used,iso,bulk;} endpoints_t;
    endpoints_t profiles[bit [23:0]],active;
    byte unsigned selected[byte unsigned],current;
    bit loaded[byte unsigned];

    function bit install(input logic [31:0] d[$]);
      endpoints_t candidate[bit [23:0]];
      int owner[int];
      int pos,len,remaining,lane,num,alt,cfg;
      bit [23:0] key;
      if(d.size()<9 || d[0]!=9 || d[1]!=2 || d.size()!=d[2]+256*d[3] || !d[5]) return 0;
      foreach(d[i]) if($isunknown(d[i]) || d[i]>255) return 0;
      cfg=d[5];
      if(current==cfg) return 0;
      remaining=0; num=-1; pos=9;
      while(pos<d.size()) begin
        len=d[pos];
        if(len<2 || pos+len>d.size()) return 0;
        case(d[pos+1])
          2: return 0;
          4: begin
            if(len<9 || remaining) return 0;
            num=d[pos+2]; alt=d[pos+3]; remaining=d[pos+4];
            key={cfg[7:0],num[7:0],alt[7:0]};
            if(num>=d[4] || candidate.exists(key)) return 0;
            candidate[key]='0;
          end
          5: begin
            if(len<7 || num<0 || !remaining || d[pos+2][6:4] ||
               !d[pos+2][3:0] || !d[pos+3][1:0]) return 0;
            lane={d[pos+2][7],d[pos+2][3:0]};
            if(candidate[key].used[lane] || (owner.exists(lane) && owner[lane]!=num)) return 0;
            owner[lane]=num; candidate[key].used[lane]=1;
            candidate[key].iso[lane]=d[pos+3][1:0]==1;
            candidate[key].bulk[lane]=d[pos+3][1:0]==2;
            remaining--;
          end
          default: begin end
        endcase
        pos+=len;
      end
      if(remaining) return 0;
      for(int i=0;i<d[4];i++)
        if(!candidate.exists({cfg[7:0],i[7:0],8'b0})) return 0;
      foreach(profiles[k]) if(k[23:16]==cfg) profiles.delete(k);
      foreach(candidate[k]) profiles[k]=candidate[k];
      loaded[cfg]=1;
      return 1;
    endfunction

    function void configure(byte unsigned value);
      selected.delete(); current=value; active='0;
      foreach(profiles[k]) if(k[23:16]==value && !k[7:0]) begin
        selected[k[15:8]]=0;
        active|=profiles[k];
      end
    endfunction
    function bit supports(byte unsigned num,alt);
      return profiles.exists({current,num,alt});
    endfunction
    function bit [31:0] switch_to(byte unsigned num,alt);
      endpoints_t prior,next_set;
      if(!supports(num,alt)) return 0;
      prior=profiles[{current,num,selected[num]}];
      next_set=profiles[{current,num,alt}];
      selected[num]=alt;
      active=(active & ~prior) | next_set;
      return prior.used | next_set.used;
    endfunction
    function bit enabled(bit rd,bit [3:0] ep);
      return !ep || !loaded.num() || active.used[{rd,ep}];
    endfunction
  endclass
endpackage

interface usb20_if(input logic clk, rst_n);
  timeunit 1ns; timeprecision 1ps;
  // Only the active agent calls idle and transfer. Wire inputs to external pins.
  logic dp_out;
  logic dm_out;
  logic oe;
  wire dp_in;
  wire dm_in;
  modport peer(input dp_out, dm_out, oe, output dp_in, dm_in);
  task automatic tick(); @(negedge clk); endtask
  task automatic sample_edge(); @(posedge clk); endtask
  bit high_speed=0;
  bit hs_full_speed_term=0,hs_reset_probe=0;
  bit fs_low_speed_active=0,fs_pre_decode=0;
  bit host_lpm_in_l1,lpm_low_speed,host_lpm_besl;
  realtime host_lpm_residency_until,host_lpm_service_at;
  usb20_chk_pkg::lpm_attributes_t host_lpm_accepted;

  function automatic void clear_host_lpm();
    if(host_lpm_in_l1) hs_full_speed_term=0;
    host_lpm_in_l1=0; host_lpm_besl=0;
    host_lpm_residency_until=0;
    host_lpm_accepted='0;
  endfunction
  always @(negedge rst_n) begin clear_host_lpm(); host_lpm_service_at=0; end
  task automatic finish_packet(input bit sof);
    if(high_speed) begin
      dp_out=!dp_out; dm_out=!dp_out; repeat(sof?40:8) tick();
      dp_out=0; dm_out=0;
    end else begin
      dp_out=0; dm_out=0; repeat(2) tick(); dp_out=1; tick();
    end
    oe=0;
  endtask
  int ones;
  task automatic emit_bit(input bit v);
    if(!v) dp_out=!dp_out;
    dm_out=!dp_out; tick();
    ones=v?ones+1:0;
    if(ones==6) begin dp_out=!dp_out; dm_out=!dp_out; tick(); ones=0; end
  endtask
  task automatic idle();
    dp_out='0; dm_out='0; oe='0; dp_out=1;
    hs_full_speed_term=0; hs_reset_probe=0; fs_low_speed_active=0;
    clear_host_lpm(); host_lpm_service_at=0;
  endtask
  task automatic emit_packet_pid(input bit [3:0] pid);
    bit [7:0] pid_byte;
    pid_byte={~pid,pid};
    oe=1; dp_out=1; dm_out=0; ones=0;
    repeat(high_speed?31:7) emit_bit(0);
    emit_bit(1);
    for(int i=0;i<8;i++) emit_bit(pid_byte[i]);
  endtask

  task automatic emit_token_payload(input bit [10:0] token);
    bit [4:0] crc;
    bit mix;
    crc='1;
    for(int i=0;i<11;i++) begin
      mix=crc[0]^token[i]; crc>>=1;
      if(mix) crc^=5'h14;
      emit_bit(token[i]);
    end
    for(int i=0;i<5;i++) emit_bit(!crc[i]);
  endtask

  task automatic transfer(
    input bit [3:0] pid,
    input bit [6:0] addr,
    input bit [3:0] ep,
    output logic [31:0] result);
    result='0;
    if(!(high_speed && (pid inside {4,12})) && !(pid inside {4'h2,4'ha,4'he,4'h1,4'h9,4'hd,4'h6})) $fatal(1,"Unsupported PID");
    emit_packet_pid(pid);
    if(pid[1:0]==1 || pid==4) emit_token_payload({ep,addr});
    finish_packet(pid==5);
  endtask
  clocking mon @(posedge clk);
    default input #1step;
    input rst_n, dp_out, dm_out, oe, dp_in, dm_in;
  endclocking
  usb20_checker u_checker (.*);
  `include "usb20_block.svh"
endinterface
