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

  // Opt in before releasing reset. These checks assume connected pins.
  bit strict_pins=0;
  a_usb20_enable: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (1) |-> (!$isunknown(oe))) else $error("USB20_PIN_ENABLE");
  c_usb20_enable_trigger: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (1));
  a_usb20_se1: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (oe) |-> (!(dp_out && dm_out))) else $error("USB20_PIN_SE1");
  c_usb20_se1_trigger: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (oe));
endinterface
