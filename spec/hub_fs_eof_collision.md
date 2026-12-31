# Full-speed hub EOF and repeater collision handling

The full-speed repeater shares the SOF-based timer with the high-speed repeater. Two SOFs spaced between 11,958 and 12,042 full-speed bit times lock the full-speed timer. Their start timestamps set the next predicted boundary. The high-speed offsets and interval tolerance are unchanged. Reset or receiver suspend clears synchronization, and a gap outside the tolerance requires a new consecutive pair.

| Event | Full-speed behavior |
|---|---|
| EOF1, 32 full-speed bit times before the predicted frame boundary | Gate further downstream-to-upstream repetition. If an upstream-directed packet is still active, the hub generates two full-speed bit times of SE0 followed by one bit time of J. This applies even when the original source is low-speed. |
| EOF2, 10 full-speed bit times before the boundary | Disable each enabled repeater port that still transmits without ending its packet. A port that has already completed an SE0-to-J EOP is not disabled. Set C_PORT_ENABLE and add the port to the hub status interrupt bitmap. |
| CLEAR_FEATURE(C_PORT_ENABLE), then PORT_RESET | Acknowledge the change, then reset the port to restore its forwarding path. |

Both repeater speeds select an upstream return owner. A second overlapping native downstream transmitter is blocked for the rest of its current packet, even if the owner releases first. Another packet from that port can compete after it releases its output-enable. Requests seen together are considered in port-number order. Return claims observed during the EOF cutoff cannot re-enter midway through an old packet when the next SOF arrives.

Read `hub.fs_babble_events[port]` and `hub.repeater_collisions[port]` for diagnostics. Fault detection uses the digital transmit-direction and line-state signals supplied by the port fixture. The optional global wake path supports cascaded full-speed hubs. Analog squelch thresholds remain separate. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 11.2.3, 11.2.5, 11.6.4, 11.8.1 and 11.8.3.

~~~systemverilog

  import usb20_vip_pkg::*;
  logic rst_n,fs_clk,ls_clk;
  tri up_dp,up_dm,lo_dp,lo_dm;
  wire hp,hm,he,fp,fm,fe,rp,rm,re,lp,lm,le;
  wire host_clk=host.fs_low_speed_active?ls_clk:fs_clk;

  usb20_if host(host_clk,rst_n);
  usb20_responder_if hub(fs_clk,rst_n,up_dp,up_dm,hp,hm,he);
  usb20_responder_if low_peer(ls_clk,rst_n,lo_dm,lo_dp,lp,lm,le);
  usb20_fs_hub_port #(.PORT_NO(2)) port2(
    .hub(hub),.fs_bit_clk(fs_clk),
    .upstream_dp(host.dp_out),.upstream_dm(host.dm_out),.upstream_oe(host.oe),
    .device_dp(lo_dp),.device_dm(lo_dm),.device_oe(le),
    .down_dp(fp),.down_dm(fm),.down_oe(fe),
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
  assign lo_dp=fe?fp:1'bz;
  assign lo_dm=fe?fm:1'bz;
  assign lo_dp=le?lm:1'bz;
  assign lo_dm=le?lp:1'bz;
  pullup(up_dp);
  pulldown(up_dm);
  pullup(lo_dm);
  pulldown(lo_dp);

  task automatic start_hub();
    hub.fs_repeater_enable=1;
    hub.hub_address=1;
    low_peer.fs_bus_reset_enable=1;
    low_peer.max_packet=8;
    fork
      hub.serve();
      low_peer.serve();
    join
  endtask

  task automatic port2_status(output logic [31:0] data[$],output bit ok);
    host.control_request(1,64'h0004_0002_0000_00a3,64,data,ok);
  endtask

  task automatic acknowledge_enable_change(output bit ok);
    logic [31:0] data[$];
    host.control_request(1,64'h0000_0002_0011_0123,64,data,ok);
  endtask

  task automatic reset_port2(output bit ok);
    logic [31:0] data[$];
    host.control_request(1,64'h0000_0002_0004_0323,64,data,ok);
  endtask

  task automatic read_ls_device_descriptor(usb20_agent agent);
    usb20_control_request_seq seq=new();
    seq.command.p_addr=0;
    seq.command.p_setup_bytes=64'h0008_0000_0100_0680;
    seq.command.p_max_packet=8;
    seq.command.p_low_speed_via_hub=1;
    seq.start(agent.sequencer);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Cascaded full-speed hub global wake

See [Relay global resume through cascaded full-speed USB hubs](hub_fs_global_wake.md). Runtime qualification remains NOT_RUN.
