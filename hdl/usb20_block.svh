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
