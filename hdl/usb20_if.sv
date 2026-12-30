// SPDX-License-Identifier: Apache-2.0
package usb20_service_types;
  timeunit 1ns; timeprecision 1ps;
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
  endtask
  task automatic transfer(
    input bit [3:0] pid,
    input bit [6:0] addr,
    input bit [3:0] ep,
    output logic [31:0] result);
    bit [10:0] token;
    bit [4:0] crc;
    bit [7:0] pid_byte;
    bit mix;
    result='0;
    if(!(high_speed && (pid inside {4,12})) && !(pid inside {4'h2,4'ha,4'he,4'h1,4'h9,4'hd,4'h6})) $fatal(1,"Unsupported PID");
    token={ep,addr}; pid_byte={~pid,pid}; crc=31;
    oe=1; dp_out=1; dm_out=0; ones=0;
    repeat(high_speed?31:7) emit_bit(0); emit_bit(1);
    for(int i=0;i<8;i++) emit_bit(pid_byte[i]);
    if(pid[1:0]==1 || pid==4) begin
      for(int i=0;i<11;i++) begin
        mix=crc[0]^token[i]; crc=crc>>1; if(mix) crc^=5'h14;
        emit_bit(token[i]);
      end
      for(int i=0;i<5;i++) emit_bit(!crc[i]);
    end
    finish_packet(pid==5);
  endtask
  clocking mon @(posedge clk);
    default input #1step;
    input rst_n, dp_out, dm_out, oe, dp_in, dm_in;
  endclocking
  usb20_checker u_checker (.*);
  `include "usb20_block.svh"
endinterface
