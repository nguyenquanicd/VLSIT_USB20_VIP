# Downstream hot plug and speed detection

An attached `usb20_tt_port` instance can observe a device being connected or removed on its shared D+/D- nets. Supply bias that resolves the unplugged pair to SE0 and lets the connected device produce idle J. Leave the default parameters for a fixture with a permanently connected and enabled peer.

| Port parameters | Behavior |
|---|---|
| DETECT_CONNECTION=1 | Discover connection and disconnection on the wires. LOW_SPEED chooses the expected idle polarity and supplied bit clock. |
| AUTO_SPEED=1 | Enable connection detection and accept either idle polarity. Supply a 12 MHz bit clock. A D+ pull-up selects full speed and a D- pull-up selects low speed with the internally divided 1.5 MHz bit clock. |

A stable idle polarity for 2.5 µs connects the port and latches C_PORT_CONNECTION. On the software side, debounce the connection for at least 100 ms before issuing PORT_RESET. The port stays disabled until a successful reset. After reset, allow 10 ms of recovery before sending translated data to the newly attached device.

The disconnect detector qualifies continuous SE0 or SE1 for 2.5 µs while the hub transmitter is off. Ignore normal detach detection during reset or resume and for the first 4 ms after entering suspend or disabled state. A qualified detach disables the port, discards outstanding translated work and latches C_PORT_CONNECTION. The next attachment can use the other speed when AUTO_SPEED is enabled.

GET_STATUS returns PORT_CONNECTION and PORT_LOW_SPEED for the current attachment. CLEAR_FEATURE(C_PORT_CONNECTION) clears only that port's connection latch. When configured, the hub's interrupt IN bitmap includes the changed port until the latch is cleared. Other ports can continue using the hub while a device is replaced.

This is a digital D+/D- model of powered full-speed and low-speed ports. The optional hub power model adds logical VBUS and over-current signaling to this mode. Use the high-speed-capable port wrapper when a downstream device must negotiate high speed after attachment. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 7.1.7.3, 11.5.1, 11.5.2.2 and 11.24.2.

~~~systemverilog

  logic hs_clk,fs_clk,rst_n;
  logic attached,low_speed_device;
  wire hp,hm,he,dp_out,dm_out,port_oe;
  tri dp,dm,port_dp,port_dm;
  usb20_if host(hs_clk,rst_n);
  usb20_responder_if hub(hs_clk,rst_n,dp,dm,hp,hm,he);
  usb20_tt_port #(.PORT_NO(1),.AUTO_SPEED(1)) port1(
    hub,fs_clk,port_dp,port_dm,dp_out,dm_out,port_oe
  );

  assign host.dp_in=dp;
  assign host.dm_in=dm;
  assign dp=host.oe?host.dp_out:1'bz;
  assign dm=host.oe?host.dm_out:1'bz;
  assign dp=he?hp:1'bz;
  assign dm=he?hm:1'bz;
  assign port_dp=port_oe?dp_out:1'bz;
  assign port_dm=port_oe?dm_out:1'bz;
  assign (weak1,weak0) port_dp=attached && !low_speed_device?1'b1:1'b0;
  assign (weak1,weak0) port_dm=attached && low_speed_device?1'b1:1'b0;

  task automatic start_hub();
    host.high_speed=1;
    hub.high_speed=1;
    hub.split_hub=1;
    hub.hub_address=1;
    hub.serve();
  endtask

  task automatic status_port1(output logic [31:0] data[$],output bit ok);
    host.control_request(1,64'h0004_0001_0000_00a3,64,data,ok);
  endtask

  task automatic reset_port1(output bit ok);
    logic [31:0] data[$];
    host.control_request(1,64'h0000_0001_0004_0323,64,data,ok);
  endtask

  task automatic clear_connection_change(output bit ok);
    logic [31:0] data[$];
    host.control_request(1,64'h0000_0001_0010_0123,64,data,ok);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Hub port power and over-current

See [Model USB hub port power groups and overcurrent status](hub_port_power.md). Runtime qualification remains NOT_RUN.

## High-speed downstream repeater ports

See [Add negotiated high-speed USB downstream repeater ports](hub_hs_port.md). Runtime qualification remains NOT_RUN.
