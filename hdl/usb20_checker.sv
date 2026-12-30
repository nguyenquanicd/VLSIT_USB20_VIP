interface usb20_checker(
  input logic clk,
  input logic rst_n,
  input logic dp_out,
  input logic dm_out,
  input logic oe,
  input logic dp_in,
  input logic dm_in
);
  timeunit 1ns; timeprecision 1ps;
  a_usb20_001: assert property (@(posedge clk) disable iff (rst_n!==1'b1)
    oe |-> !$isunknown({dp_out,dm_out})) else $error(usb20_chk_pkg::CHECK_ID);
  c_usb20_activity: cover property (@(posedge clk) disable iff (rst_n!==1'b1)
    oe || !dp_in || dm_in);
  c_usb20_fault_condition: cover property (@(posedge clk) disable iff (rst_n!==1'b1)
     (oe));
 endinterface
