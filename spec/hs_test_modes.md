# USB high-speed test modes and hub port indicators

For a high-speed hub, use SET_FEATURE(PORT_TEST) with the downstream port number in the low byte of wIndex and the test selector in its high byte. Use a high-speed-capable downstream wrapper and configure the hub first. Suspend all enabled downstream ports before entering test mode. The test selection takes effect after the status stage. The hub reports PORT_TEST through GET_PORT_STATUS. Cycle the hub's reset to leave the test mode.

For an upstream high-speed responder, use the standard device-recipient SET_FEATURE(TEST_MODE) with zero in the low byte of wIndex. The mode begins after the status stage and exits on fixture power-cycle reset. The host must allow that stage to complete before applying any related stimulus.

| Selector | Digital behavior |
|---|---|
| 1, Test_J | Drive steady high-speed J. |
| 2, Test_K | Drive steady high-speed K. |
| 3, Test_SE0_NAK | Remain in receive mode. The upstream responder answers a valid IN token with NAK. A downstream hub port keeps its transmitter idle. |
| 4, Test_Packet | Transmit the 53-byte USB test payload as a repeating high-speed DATA0 with CRC16 and high-speed EOP. |
| 5, Test_Force_Enable | On a downstream high-speed hub port, forward upstream traffic even with no attached device. GET_PORT_STATUS exposes the fixture's attachment indication. |

Advertise indicator support with wHubCharacteristics bit 7. Use SET_FEATURE(PORT_INDICATOR) and the high byte of wIndex to select automatic (0), amber (1), green (2) or off (3). CLEAR_FEATURE returns the port to automatic mode. Read `hub_port_indicator(port)` for the current digital color. In automatic mode an enabled operational port is green, a modeled over-current is amber, and inactive ports are off. Hub suspend or loss of USB configuration turns the indicators off. Software can alternate manual selectors to exercise an indicator blink sequence.

The digital interface models line states, test packets and indicator control. Measurements of analog drive, impedance, eye opening and disconnect thresholds use an electrical fixture. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 7.1.20, 9.4.9, 11.5.3 and 11.24.2.13.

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

  task automatic select_port2_test(input byte unsigned selector,output bit ok);
    logic [31:0] data[$];
    host.control_request(1,{16'd0,selector,8'd2,16'd21,16'h0323},64,data,ok);
  endtask

  task automatic select_port2_indicator(input byte unsigned color,output bit ok);
    logic [31:0] data[$];
    host.control_request(1,{16'd0,color,8'd2,16'd22,16'h0323},64,data,ok);
  endtask

  task automatic select_device_test(input byte unsigned selector,output bit ok);
    logic [31:0] data[$];
    host.control_request(1,{16'd0,selector,8'd0,16'd2,16'h0300},64,data,ok);
  endtask

  task automatic reset_port2(output bit ok);
    logic [31:0] data[$];
    host.control_request(1,64'h0000_0002_0004_0323,64,data,ok);
  endtask

~~~


Runtime qualification remains NOT_RUN.
