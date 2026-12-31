# Full-speed USB hub and low-speed PRE

Enable `fs_repeater_enable` with the upstream responder in full-speed mode. Attach `usb20_fs_hub_port` instances using a 12 MHz clock. The wrapper detects the pull-up polarity and derives the 1.5 MHz clock for low-speed port work. Use resolved pins and direction indications on the digital fixture. Hub class requests, port reset and the status endpoint reuse the same EP0 responder. TT class requests remain available on a high-speed split hub.

| Direction | Behavior |
|---|---|
| Downstream, full-speed | Repeat host traffic on enabled full-speed ports. Low-speed transmitters stay gated during ordinary full-speed packets. |
| Downstream, low-speed | Detect a full-speed SYNC and PRE PID. Drive proper idle polarity during setup, enable low-speed outputs for the following packet and close them at EOP. Swap D+/D- on the low-speed physical segment. |
| Upstream, full-speed or low-speed | Repeat a device's response to the upstream bus in full-speed polarity. A low-speed device transmits its response at its own bit rate without PRE. |
| Full-speed SOF | Repeat the SOF to enabled full-speed ports and generate a low-speed keep-alive once per frame on enabled low-speed ports. |

For low-speed control and interrupt exchange through the hub, set `p_low_speed_via_hub` on `usb20_host_transaction_seq` or `usb20_control_request_seq`. The corresponding interface methods accept the same optional trailing flag. The host emits PRE and a four-full-speed-bit setup interval before each downstream low-speed packet. Select a one-bit reference clock for the host using `fs_low_speed_active` as in the example. The API uses an eight-byte payload limit and eight-byte EP0 packets for low-speed control transfers. In the example, wait for port attachment, issue PORT_RESET and allow reset recovery before reading the descriptor at address zero.

The repeater uses digital output-enable indications. The frame guard generates the full-speed EOP at EOF1 and blocks overlapping downstream returns. Cascaded full-speed global remote wake uses the optional global resume path. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 8.6.5, 11.8.4 and 11.8.4.1.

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

## Full-speed hub EOF and repeater collisions

See [Protect USB full-speed frame boundaries and block repeater collisions](hub_fs_eof_collision.md). Runtime qualification remains NOT_RUN.

## Cascaded full-speed hub global wake

See [Relay global resume through cascaded full-speed USB hubs](hub_fs_global_wake.md). Runtime qualification remains NOT_RUN.
