`include "usb20_defines.svh"
package usb20_chk_pkg;
  timeunit 1ns; timeprecision 1ps;
  localparam string CHECK_ID = `USB20_VIP_CHECK_ID;
  localparam bit [3:0] EXT_PID=4'h0, LPM_SUBPID=4'h3;
  localparam int unsigned LPM_FS_RESPONSE_TICKS=17, LPM_HS_RESPONSE_TICKS=776;
  localparam time LPM_LS_RETRY_START=16us;
  localparam time LPM_LS_PREFIX_BUDGET=28us;
  typedef enum bit [1:0] {
    HUB_LPM_ENTER,HUB_LPM_RESUME,HUB_LPM_ACK_CHANGE
  } hub_lpm_action_t;

  typedef struct packed {
    logic [1:0] reserved;
    logic remote_wake;
    logic [3:0] hird,link_state;
  } lpm_attributes_t;
  typedef struct packed {
    logic [15:0] bcd_usb;
    bit bos_available,usb20_extension,lpm;
    logic [31:0] usb20_attributes;
  } lpm_capability_t;

  function automatic bit decode_lpm_bos(input logic [31:0] bytes[$],
      output lpm_capability_t capability);
    lpm_capability_t result;
    int unsigned pos,length,count,total;
    result='0; capability='0;
    if(bytes.size()<5) return 0;
    foreach(bytes[i]) if($isunknown(bytes[i]) || bytes[i]>255) return 0;
    total={bytes[3][7:0],bytes[2][7:0]};
    if(bytes[0]!=5 || bytes[1]!=8'h0f || total!=bytes.size()) return 0;
    pos=5; count=0;
    while(pos<total) begin
      length=bytes[pos];
      if(length<3 || length>total-pos || bytes[pos+1]!=8'h10) return 0;
      if(bytes[pos+2]==2) begin
        if(result.usb20_extension || length!=7) return 0;
        result.usb20_extension=1;
        result.usb20_attributes={bytes[pos+6][7:0],bytes[pos+5][7:0],
                                 bytes[pos+4][7:0],bytes[pos+3][7:0]};
        result.lpm=result.usb20_attributes[1];
      end
      pos+=length;
      count++;
    end
    if(count!=bytes[4]) return 0;
    result.bos_available=1; capability=result;
    return 1;
  endfunction
endpackage
