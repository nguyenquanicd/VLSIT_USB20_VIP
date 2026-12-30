module usb20_item_test;
  timeunit 1ns; timeprecision 1ps;
  import usb20_vip_pkg::*;
  initial begin
    usb20_item item;
    item=new();
    if ({item.pid, item.addr, item.ep} !== 15'd4096)
      $fatal(1,"Default request changed");
  end
endmodule
