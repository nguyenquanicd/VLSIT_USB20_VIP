# High-speed hub microframe EOF and babble isolation

The digital high-speed repeater tracks the start of every valid upstream SOF, including successive microframes with the same frame number. Two SOFs spaced within the USB high-speed interval tolerance (59,904 to 60,096 bit times) lock the timer. The last interval predicts the next microframe boundary. Reset or upstream suspend clears lock. A valid SOF starts a fresh interval, and a gap outside the tolerance requires another consecutive pair to regain lock.

| Timing or request | Effect |
|---|---|
| EOF1, 560 bit times before the predicted boundary | Disconnect downstream-to-upstream packet repetition for the remainder of the microframe. Downstream forwarding remains available for the host's next SOF. |
| EOF2, 64 bit times before the predicted boundary | Disable each enabled native high-speed port whose downstream transmitter still drives a non-idle line state. FS/LS translated traffic are outside this native repeater check. |
| GET_STATUS and hub interrupt IN | PORT_ENABLE clears, while C_PORT_ENABLE latches and sets the corresponding port bit in the hub interrupt bitmap. Other ports keep their state. |
| CLEAR_FEATURE(C_PORT_ENABLE) and PORT_RESET | Clearing the change latch acknowledges the fault. A successful reset restores the affected port and renegotiates its speed. |

Read `hub.hs_babble_events[port]` for the per-port detection count. Keep the upstream SOF cadence running. The guard uses decoded SOF timestamps and the digital transmit-direction and idle indications provided to `usb20_hs_hub_port`. Full-speed EOP and shared digital collision handling use the companion frame guard. Analog elasticity-buffer timing remains separate. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 11.2.3, 11.2.5 and 11.8.1.

~~~systemverilog

  logic hs_clk,fs_clk,rst_n,attached;
  tri up_dp,up_dm,dn_dp,dn_dm;
  wire hp,hm,he,pp,pm,pe,bp,bm,be,rp,rm,re,probe;
  wire device_clk=peer.high_speed?hs_clk:fs_clk;

  usb20_if host(hs_clk,rst_n);
  usb20_responder_if hub(hs_clk,rst_n,up_dp,up_dm,hp,hm,he);
  usb20_responder_if peer(device_clk,rst_n,dn_dp,dn_dm,pp,pm,pe);
  usb20_hs_hub_port #(.PORT_NO(2)) port2(
    .hub(hub),.fs_bit_clk(fs_clk),.device_present(attached),
    .upstream_dp(host.dp_out),.upstream_dm(host.dm_out),.upstream_oe(host.oe),
    .device_dp(dn_dp),.device_dm(dn_dm),.device_oe(pe),
    .down_dp(bp),.down_dm(bm),.down_oe(be),.reset_probe(probe),
    .return_dp(rp),.return_dm(rm),.return_oe(re)
  );

  assign host.dp_in=up_dp;
  assign host.dm_in=up_dm;
  assign up_dp=host.oe?host.dp_out:1'bz;
  assign up_dm=host.oe?host.dm_out:1'bz;
  assign up_dp=he?hp:1'bz;
  assign up_dm=he?hm:1'bz;
  assign up_dp=re?rp:1'bz;
  assign up_dm=re?rm:1'bz;
  assign (weak1,weak0) up_dp=hub.hs_full_speed_term || host.hs_full_speed_term;
  assign (weak1,weak0) up_dm=1'b0;
  assign dn_dp=be?bp:1'bz;
  assign dn_dm=be?bm:1'bz;
  assign dn_dp=attached && pe?pp:1'bz;
  assign dn_dm=attached && pe?pm:1'bz;
  assign (pull1,pull0) dn_dp=probe?1'b0:1'bz;
  assign (pull1,pull0) dn_dm=probe?1'b0:1'bz;
  assign (weak1,weak0) dn_dp=attached && (!peer.high_speed || peer.hs_full_speed_term);
  assign (weak1,weak0) dn_dm=1'b0;

  task automatic configure_hub();
    host.high_speed=1;
    hub.high_speed=1;
    hub.hub_address=1;
    hub.split_hub=1;
    hub.hs_suspend_enable=1;
    hub.hub_global_resume_enable=1;
    peer.hs_chirp_enable=1;
    peer.hs_suspend_enable=1;
    fork
      hub.serve();
      peer.serve();
    join
  endtask

  task automatic observe_port2(output logic [31:0] data[$], output bit ok);
    host.control_request(1,64'h0004_0002_0000_00a3,64,data,ok);
  endtask

  task automatic acknowledge_port2_enable_change(output bit ok);
    logic [31:0] data[$];
    host.control_request(1,64'h0000_0002_0011_0123,64,data,ok);
  endtask

  task automatic reset_port2(output bit ok);
    logic [31:0] data[$];
    host.control_request(1,64'h0000_0002_0004_0323,64,data,ok);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Full-speed hub and low-speed PRE

See [Repeat full and low speed USB traffic through a full-speed hub](hub_fs_repeater.md). Runtime qualification remains NOT_RUN.

## Full-speed hub EOF and repeater collisions

See [Protect USB full-speed frame boundaries and block repeater collisions](hub_fs_eof_collision.md). Runtime qualification remains NOT_RUN.
