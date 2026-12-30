// SPDX-License-Identifier: Apache-2.0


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
    oe=1; dp_out=0; dm_out=0; repeat(reset_bits) tick();
    oe=0; return;
  end
  if(pid>15 || addr>127 || ep>15 || frame_number>2047) begin status=1; return; end
  if(pid inside {1,9,13,2,10,14}) begin transfer(pid[3:0],addr[6:0],ep[3:0],tmp); return; end
  if(!(pid inside {3,11,7,15,5}) || words.size()>1023) begin status=1; return; end
  oe=1; dp_out=1; dm_out=0; ones=0;
  repeat(7) emit_bit(0); emit_bit(1);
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
  dp_out=0; dm_out=0; repeat(2) tick(); dp_out=1; tick(); oe=0;
  end
endtask

// Capture from resolved bus inputs. The UVM driver supplies the watchdog.
task automatic capture_frame(
    output logic [31:0] words[$],
    output logic [31:0] responses[$],
    output int unsigned status);

  logic stream[$];
  logic last_dp,v,mix;
  logic [7:0] b;
  logic [15:0] crc;
  int run_len,n;
  status=0; words.delete(); responses.delete(); oe=0;
  while({dp_in,dm_in}!==2'b10) tick();
  while({dp_in,dm_in}===2'b10) tick();
  last_dp=1; run_len=0;
  while({dp_in,dm_in}!==2'b00) begin
    if($isunknown({dp_in,dm_in}) || dp_in==dm_in || stream.size()>8224) begin status=2; return; end
    v=dp_in==last_dp; last_dp=dp_in;
    if(run_len==6) begin
      if(v) begin status=2; return; end
      run_len=0;
    end else begin
      stream.push_back(v); run_len=v?run_len+1:0;
    end
    tick();
  end
  tick(); if({dp_in,dm_in}!==2'b00) status=2;
  tick(); if({dp_in,dm_in}!==2'b10) status=2;
  n=stream.size();
  if(run_len==6 || n<16 || n%8) begin status=2; return; end
  for(int j=0;j<8;j++) b[j]=stream[j];
  if(b!=8'h80) status=2;
  for(int j=0;j<8;j++) b[j]=stream[8+j];
  if(b[7:4]!==~b[3:0]) status=2;
  responses.push_back(b[3:0]);
  case(b[1:0])
    3: begin
      if(n<32 || n>8216) begin status=2; return; end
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


task automatic host_packet(input int unsigned pid,addr,ep,frame_no,input logic [31:0] data[$]);
  logic [31:0] unused[$],info[$];
  int unsigned status;
  transfer_block(pid,addr,ep,frame_no,0,data,unused,info,status);
  repeat(2) tick();
endtask
task automatic host_transaction(input int unsigned token,addr,ep,input bit toggle,
  inout logic [31:0] data[$],output int unsigned response_pid);
  logic [31:0] info[$],bytes[$];
  int unsigned status;
  response_pid=0;
  if(!(token inside {1,9,13})) return;
  host_packet(token,addr,ep,0,{});
  if(token!=9) host_packet(toggle?11:3,0,0,0,data);
  capture_frame(bytes,info,status);
  if(status || !info.size()) return;
  response_pid=info[0];
  if(token==9 && (response_pid inside {3,11})) begin
    repeat(2) tick(); host_packet(2,0,0,0,{});
    if(response_pid==(toggle?11:3)) data=bytes; else response_pid=0;
  end
endtask
task automatic control_request(input int unsigned addr,input bit [63:0] setup_bytes,
  input int unsigned max_packet,inout logic [31:0] data[$],output bit ok);
  logic [31:0] payload[$];
  int unsigned pid,n;
  bit toggle;
  ok=0; toggle=1; n=setup_bytes[63:48];
  if(!max_packet || (!setup_bytes[7] && n>data.size())) return;
  for(int i=0;i<8;i++) payload.push_back(setup_bytes[8*i+:8]);
  host_transaction(13,addr,0,0,payload,pid); if(pid!=2) return;
  if(setup_bytes[7]) data.delete();
  for(int j=0;j<n;j+=max_packet) begin
    payload.delete();
    if(setup_bytes[7]) begin
      host_transaction(9,addr,0,toggle,payload,pid);
      if(pid!=(toggle?11:3)) return;
      foreach(payload[k]) if(data.size()<n) data.push_back(payload[k]);
      if(payload.size()<max_packet) break;
    end else begin
      for(int k=j;k<n && k<j+max_packet;k++) payload.push_back(data[k]);
      host_transaction(1,addr,0,toggle,payload,pid); if(pid!=2) return;
    end
    toggle=!toggle;
  end
  payload.delete();
  if(setup_bytes[7] && n) begin host_transaction(1,addr,0,1,payload,pid); ok=pid==2; end
  else begin host_transaction(9,addr,0,1,payload,pid); ok=pid==11 && payload.size()==0; end
endtask
