`include "usb20_defines.svh"
package usb20_chk_pkg;
  timeunit 1ns; timeprecision 1ps;
  localparam string CHECK_ID = `USB20_VIP_CHECK_ID;
  localparam bit [3:0] EXT_PID=4'h0, LPM_SUBPID=4'h3;
  typedef struct packed {
    bit [1:0] reserved;
    bit remote_wake;
    bit [3:0] hird,link_state;
  } lpm_attributes_t;
endpackage
