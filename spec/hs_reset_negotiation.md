# USB high-speed reset and chirp negotiation

Use `usb20_if.host_reset_negotiate` or `usb20_host_reset_negotiate_seq` while the host owns an idle direct link. Supply a reset interval of at least 50 ms for a root port or 10 ms for other controlling ports. Enable `hs_chirp_enable` on the digital responder. Use continuous full-speed and high-speed reference clocks and select one bit per reference cycle according to each peer's current `high_speed` value.

The harness models reset SE0 through `host.hs_reset_probe`. Drive it at a strength that overrides the full-speed idle pull-up but yields to the device's driven K. Normal host and device signaling uses the outer output-enable and a stronger drive. The example uses SystemVerilog resolved strengths. Use the responder's `hs_full_speed_term` with its idle pull-up when high-speed suspend is enabled. This is a digital reset handshake.

| Phase | Behavior |
|---|---|
| Reset probe | Host asserts SE0. The responder detects sustained reset, clears address and endpoint state and sends a 1.2 ms K. A host waiting for chirp accepts an uninterrupted K of at least 1 ms ending in the first 7 ms of reset. |
| Speed selection | The host sends alternating 50 µs K and J intervals. The responder requires six alternating qualified intervals starting with K and switches to high-speed timing. If it cannot qualify the sequence within 2 ms after its chirp, it returns to full-speed. |
| End of reset | The host ends chirps 200 to 300 µs before release and holds SE0. It then emits the selected speed's SOFs for the 10 ms recovery interval. The responder remains in reset processing through the chirp tail. |
| Protocol state | Reset clears stale endpoint state on both sides, preserves device descriptors and leaves enumeration to the existing enumeration API. |

Status 0 returns high-speed, 2 returns full-speed, 1 indicates invalid arguments or host ownership, 3 indicates missing or unexpected idle after release, and 4 indicates fixture reset during the service. Set the sequencer watchdog above the whole reset and recovery interval.

This service drives the complete negotiation on a direct digital link. The existing chirp stimulus and detection APIs remain available as individual operations. The optional downstream hub repeater uses this handshake with non-root reset timing. Analog termination characterization remains separate. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), section 7.1.7.5 and Table 7-13.

~~~systemverilog

  import usb20_vip_pkg::*;
  logic rst_n,fs_clk,hs_clk;
  tri dp,dm;
  wire peer_dp,peer_dm,peer_oe;
  wire host_clk=host.high_speed?hs_clk:fs_clk;
  wire device_clk=peer.high_speed?hs_clk:fs_clk;
  usb20_if host(host_clk,rst_n);
  usb20_responder_if peer(device_clk,rst_n,dp,dm,peer_dp,peer_dm,peer_oe);
  assign host.dp_in=dp;
  assign host.dm_in=dm;
  assign dp=host.oe?host.dp_out:1'bz;
  assign dm=host.oe?host.dm_out:1'bz;
  assign dp=peer_oe?peer_dp:1'bz;
  assign dm=peer_oe?peer_dm:1'bz;
  assign (pull1,pull0) dp=host.hs_reset_probe?1'b0:1'bz;
  assign (pull1,pull0) dm=host.hs_reset_probe?1'b0:1'bz;
  assign (weak1,weak0) dp=!peer.high_speed || peer.hs_full_speed_term;
  assign (weak1,weak0) dm=1'b0;

  task automatic start_peer();
    peer.hs_chirp_enable=1;
    peer.hs_suspend_enable=1;
    peer.serve();
  endtask

  task automatic reset_root_port(usb20_agent agent,usb20_cfg cfg);
    usb20_host_reset_negotiate_seq seq=new();
    host.idle();
    cfg.max_cycles=30000000;
    seq.command.p_reset_time=50ms;
    seq.command.p_root_port=1;
    seq.start(agent.sequencer);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## High-speed downstream repeater ports

See [Add negotiated high-speed USB downstream repeater ports](hub_hs_port.md). Runtime qualification remains NOT_RUN.
