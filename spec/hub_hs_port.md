# High-speed downstream ports on a USB 2.0 hub

Use `usb20_hs_hub_port` on a split hub with a high-speed upstream link. Supply a 12 MHz reference clock for its underlying full-speed transaction translator. The port detects full-speed or low-speed attachment. A PORT_RESET on a D+ attachment drives the non-root chirp sequence. After a valid chirp, GET_STATUS reports PORT_HIGH_SPEED. Full-speed fallback and low-speed attachments continue to use translated SPLIT transactions. A bare `usb20_tt_port` remains available for full-speed and low-speed fixtures.

The native high-speed path repeats line states in both directions without packet buffering. Supply the upstream transmitter's pins and output-enable, with the device return path wired to the same resolved upstream bus as the hub controller. Supply the downstream peer's resolved pins and output-enable. These direction indications belong to the digital fixture boundary. When using multiple ports, connect each port's return outputs to the resolved upstream bus using its return_oe. The host assigns unique addresses and schedules traffic.

Connect reset_probe to pull-strength zero on each downstream pin during chirp so a device-driven K overrides it. For attachment and detachment, supply device_present from the fixture. High-speed idle is SE0, so a negotiated port uses this indication to represent the disconnect envelope event. On a full-speed or low-speed bus the port continues to use the line-state detector. The example uses resolved pulls and a separately instantiated VIP endpoint.

Native ports receive upstream SOFs directly. The host supplies the 10 ms reset recovery interval before sending data transactions to the newly reset port. A high-speed port uses the SE0 end-of-resume interval without a full-speed J tail. Global resume and remote wake use the existing hub controls.

The model uses explicit transmit-direction indications and digital detach signaling. The high-speed microframe guard isolates ports that babble through EOF2. The full-speed upstream repeater uses its own port wrapper. Analog repeated-waveform limits remain open. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 7.1.7.5, 11.1.2, 11.7 and 11.8.2.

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

  task automatic reset_port2(output bit ok);
    logic [31:0] data[$];
    host.control_request(1,64'h0000_0002_0004_0323,64,data,ok);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## High-speed hub EOF and babble isolation

See [Isolate USB high-speed hub babble at microframe EOF](hub_hs_babble.md). Runtime qualification remains NOT_RUN.

## Full-speed hub and low-speed PRE

See [Repeat full and low speed USB traffic through a full-speed hub](hub_fs_repeater.md). Runtime qualification remains NOT_RUN.

## High-speed test modes and port indicators

See [Add USB high-speed test modes and hub port indicators](hs_test_modes.md). Runtime qualification remains NOT_RUN.
