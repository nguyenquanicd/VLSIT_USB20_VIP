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
  usb20_tt_port #(.PORT_NO(2)) port2(hub,fs_clk,fs_dp,fs_dm,hp,hm,hen);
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
* ISO OUT buffers the complete payload before transmission and has no completion. ISO IN stores the returned full-speed packet before the first data completion. Allow for this latency when choosing a completion calendar. The port implements packet forwarding with independent clocks. It does not implement cut-through microframe timing, port power management, electrical attach detection or automatic downstream SOF generation.

See [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), chapters 8 and 11. Static compilation only. Runtime qualification is deferred.
