# Downstream reset and port disable in a USB 2.0 hub

Use `usb20_responder_if` in high-speed `split_hub` mode with an attached `usb20_tt_port`. The fixture starts with powered, connected and enabled full-speed or low-speed ports. Supply one downstream bit clock per port and idle pull bias for its speed. Use the hub's EP0 at the same upstream address as its SPLIT tokens.

| Request | Effect |
|---|---|
| SET_FEATURE PORT_RESET (4) | After the successful status stage, discard pending translator work for the selected port, stop its worker and drive SE0 for at least 10 ms. This also interrupts selective resume on that port. |
| GET_STATUS | Bit 4 in wPortStatus indicates reset in progress. With valid idle J after release, bit 1 indicates enabled and bit 4 in wPortChange latches reset completion. Invalid idle leaves the port disabled and latches a port-enable error in wPortChange bit 1. |
| CLEAR_FEATURE C_PORT_RESET (20) | Clear the reset-completion latch after the successful status stage. |
| CLEAR_FEATURE PORT_ENABLE (1) | Disable the selected port and stop its signaling and translation until a successful reset. A software disable does not itself set the enable-error latch. |
| CLEAR_FEATURE C_PORT_ENABLE (17) | Clear the enable-error latch. |

A successful reset re-enables that port and allows SOF or low-speed keep-alive forwarding immediately. Hold off on translated data traffic for the next 10 ms. The hub status interrupt reports a port with either latch set. Suspend, reset and enable-error latches are independently acknowledged. Traffic and reset recovery on other ports are independent.

If the downstream peer is another `usb20_responder_if`, enable its `fs_bus_reset_enable` before serving on the normalized full-speed pins. Continuous SE0 of at least 2.5 µs is recognized as a bus reset and clears the USB address, configuration, endpoint toggles, halts and queued traffic. Descriptor configuration is retained. For a low-speed digital peer, connect normalized J to the interface's DP and K to DM by swapping the physical lines. The host remains responsible for the recovery interval.

Fixed-speed ports use their declared speed. The high-speed-capable wrapper negotiates speed during reset, and the optional hub power model controls VBUS. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 7.1.7.5, 11.5.1, 11.8.2 and 11.24.2.

~~~systemverilog

  logic hs_clk, fs_clk, ls_clk, rst_n;
  tri dp, dm, fs_dp, fs_dm, ls_dp, ls_dm;
  wire hp, hm, he, fp, fm, fe, lp, lm, le;
  usb20_if host(hs_clk,rst_n);
  usb20_responder_if hub(hs_clk,rst_n,dp,dm,hp,hm,he);
  usb20_tt_port #(.PORT_NO(1)) fs_port(hub,fs_clk,fs_dp,fs_dm,fp,fm,fe);
  usb20_tt_port #(.PORT_NO(2),.LOW_SPEED(1)) ls_port(hub,ls_clk,ls_dp,ls_dm,lp,lm,le);

  assign host.dp_in=dp;
  assign host.dm_in=dm;
  assign dp=host.oe?host.dp_out:1'bz;
  assign dm=host.oe?host.dm_out:1'bz;
  assign dp=he?hp:1'bz;
  assign dm=he?hm:1'bz;
  assign fs_dp=fe?fp:1'bz;
  assign fs_dm=fe?fm:1'bz;
  assign ls_dp=le?lp:1'bz;
  assign ls_dm=le?lm:1'bz;
  pullup(fs_dp);
  pullup(ls_dm);
  pulldown(fs_dm);
  pulldown(ls_dp);

  task automatic configure_links();
    host.high_speed=1;
    hub.high_speed=1;
    hub.split_hub=1;
    hub.hub_address=7'd1;
    hub.serve();
  endtask

  task automatic reset_port(input byte unsigned port_number, output bit ok);
    logic [31:0] data[$];
    host.control_request(1,{16'd0,8'd0,port_number,16'd4,16'h0323},64,data,ok);
  endtask

  task automatic read_port(input byte unsigned port_number,
                           output logic [31:0] data[$], output bit ok);
    host.control_request(1,{16'd4,8'd0,port_number,16'd0,16'h00a3},64,data,ok);
  endtask

  task automatic acknowledge_reset(input byte unsigned port_number,
                                    output bit ok);
    logic [31:0] data[$];
    host.control_request(1,{16'd0,8'd0,port_number,16'd20,16'h0123},64,data,ok);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Downstream hot plug and speed detection

See [Detect USB hub port attachment and speed](hub_hot_plug.md). Runtime qualification remains NOT_RUN.

## High-speed downstream repeater ports

See [Add negotiated high-speed USB downstream repeater ports](hub_hs_port.md). Runtime qualification remains NOT_RUN.
