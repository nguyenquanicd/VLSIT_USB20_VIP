# USB transaction translator ports

Enable split_hub and high_speed, choose a hub_address and instantiate one usb20_tt_port per connected port. PORT_NO must be unique and in 1 through 127. The port drives actual token, data and handshake packets onto a resolved digital pair. Attach a device RTL interface or the optional stimulus responder. The responder is not a qualification DUT.

## Full-speed wiring

This snippet goes inside a testbench. Supply reset and clocks, resolve the upstream HS pair outside the snippet, and configure device descriptors and endpoint queues before issuing traffic. Each clock has one period per bit. Start each serve task once. When using UVM responder components leave task ownership to their run phases.

~~~systemverilog
  logic hs_clk,fs_clk,rst_n,hs_dp,hs_dm;
  wire hs_txp,hs_txm,hs_oe;
  wire hp,hm,hen,dp,dm,den;
  tri fs_dp,fs_dm;
  pullup(fs_dp);
  pulldown(fs_dm);
  assign fs_dp=hen?hp:1'bz;
  assign fs_dm=hen?hm:1'bz;
  assign fs_dp=den?dp:1'bz;
  assign fs_dm=den?dm:1'bz;
  usb20_responder_if hub(hs_clk,rst_n,hs_dp,hs_dm,hs_txp,hs_txm,hs_oe);
  usb20_tt_port #(.PORT_NO(2),.STREAM_ISO(1),.FORWARD_SOF(1)) port2(hub,fs_clk,fs_dp,fs_dm,hp,hm,hen);
  usb20_responder_if device(fs_clk,rst_n,fs_dp,fs_dm,dp,dm,den);
  initial begin
    hub.high_speed=1; hub.split_hub=1; hub.hub_address=1;
    fork
      hub.serve();
      device.serve();
    join
  end
~~~

For a low-speed port set LOW_SPEED to one, drive a low-speed bit clock and use the reverse idle bias. The port swaps D+ and D− for its internally normalized packet engine. A second normalized VIP endpoint also needs a swapped connection. Select the matching speed in SSPLIT. Low-speed bulk and isochronous traffic are rejected.

## Request lifetime

* Start splits are still reported on the upstream responder's requests mailbox. Workers receive independent copies. Only unconnected ports use application-supplied translated queues. Never insert manual replies for attached ports.
* The worker serializes its own bus and preserves endpoint number, address, SETUP/OUT/IN and data PID. It sends ACK for accepted non-isochronous IN data. A complete split polls the cached result. NYET indicates no matching result yet. Downstream NAK and STALL propagate. Invalid responses and TIMEOUT_BITS expiry generate ERR (PID 12). Zero selects the packet engine's default timeout.
* Keep one outstanding completion per port, device, endpoint and direction. Collect all chunks before reusing a route. A second control or bulk start on an occupied route receives NAK. Each worker has forwarded and errors counters. Shared reset releases both links, clears pending work and invalidates stale responses.
* STREAM_ISO defaults to one on full-speed ports. Set it to zero for whole-packet forwarding. Manual routes use their preloaded results. An attached streaming port shares an append-only byte queue between the HS and FS handlers.

## Streaming ISO OUT

The first SSPLIT starts a downstream job. The worker waits ISO_LEAD_BITS local bit periods (default 64) to absorb arrival skew before sending the OUT token. Subsequent SSPLIT payloads append to the same packet. Schedule one 188-byte segment per microframe except for the final segment. S and E delimit beginning, middle, end and single-packet transfers. The worker emits DATA0, carries bit stuffing and CRC16 across segment boundaries, and never pauses the downstream bit clock. A missing continuation when the transmitter runs out of data forces a bad CRC and increments errors. A continuation without a beginning is dropped. The maximum assembled payload is 1023 bytes. The upstream requests mailbox publishes the assembled payload independently of downstream success.

## Streaming ISO IN

The FS receiver destuffs each byte, checks SYNC and DATA0 and retains two trailing bytes for CRC. CSPLIT can return up to 188 available bytes as MDATA before downstream EOP. With no available data the pending response is NYET. Only a successful end-of-packet and CRC check allows a final DATA0 response, which may carry zero bytes. On timeout or a late receive error, the next completion reports ERR. Treat earlier MDATA as provisional and discard it after ERR. Drain the final completion before reusing the route.

## Frame markers

With FORWARD_SOF enabled (default), the first observed HS SOF for each new frame number queues one FS SOF or LS keep-alive on each attached port. The upstream host must generate the SOF traffic. Repeated microframes with the same number do not create extra jobs. A marker waits behind an active transaction and is skipped if superseded by another frame. Read frame_markers and missed_markers on the port. Disable forwarding for independent frame scheduling.

This digital packet transport relies on the harness for bus bandwidth, clock ratios and start times. Selective suspend and host-initiated resume are available for attached ports. The downstream port wrappers support digital attachment and the hub's [logical port power and VBUS controls](hub_port_power.md). The FIFO cannot reconstruct bytes omitted by a source. Consult the connected device's timing limits when choosing the launch delay.

See [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), chapters 8 and 11. Static compilation only. Runtime qualification is deferred.

## Downstream selective suspend and host resume

See [Implement USB hub selective suspend and host resume](hub_port_suspend.md). Runtime qualification remains NOT_RUN.

## Downstream reset and port disable

See [Implement USB hub downstream reset and port disable](hub_port_reset.md). Runtime qualification remains NOT_RUN.

## Downstream hot plug and speed detection

See [Detect USB hub port attachment and speed](hub_hot_plug.md). Runtime qualification remains NOT_RUN.

## Transaction translator recovery

See [Implement USB hub transaction translator recovery](hub_tt_recovery.md). Runtime qualification remains NOT_RUN.

## High-speed downstream repeater ports

See [Add negotiated high-speed USB downstream repeater ports](hub_hs_port.md). Runtime qualification remains NOT_RUN.

## Full-speed hub and low-speed PRE

See [Repeat full and low speed USB traffic through a full-speed hub](hub_fs_repeater.md). Runtime qualification remains NOT_RUN.
