# Selective suspend and host resume on a USB hub port

A high-speed `usb20_responder_if` in `split_hub` mode handles hub port class requests on EP0 for an attached `usb20_tt_port`. Set `hub_address` to the address the host uses for SPLIT. If you enumerate the hub over EP0, use the same address for the enumerated device. The fixture models each attached port as connected, enabled and powered. Set the downstream clock to one full-speed or low-speed bit per period.

| Request | Effect |
|---|---|
| SET_FEATURE PORT_SUSPEND (2) | Stops new downstream transactions and markers after the successful status stage. An in-flight transfer may finish on the wire and its translated result is discarded. Pending work for that port is flushed. |
| CLEAR_FEATURE PORT_SUSPEND (2) | Starts host-initiated resume only on a suspended port. The worker drives K for at least 20 ms. It then drives SE0 and J for two and one low-speed bit times respectively, including on full-speed ports. |
| GET_STATUS | Returns four bytes, little-endian port status followed by port change. Status bit 2 reflects suspension. Change bit 2 latches at the end of K. |
| CLEAR_FEATURE C_PORT_SUSPEND (18) | Clears port change bit 2 after the successful status stage. |
 
Ports resume SOF or low-speed keep-alive forwarding when the EOP has ended. The upstream host supplies SOFs throughout recovery. New translated data traffic on the resumed port is held off for 10 ms after EOP. Other attached ports continue independently. Shared reset aborts signaling and clears pending work and suspend status.

The port also accepts device-initiated wake while the hub is active and reports completion through the optional hub status endpoint. Port reset and disable have separate hub requests. Attach and detach detection can be enabled per port. Global suspend and upstream wake use the optional hub-wide resume path. Port power switching is configured separately. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 7.1.7.7, 11.5.1 and 11.24.2.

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

  task automatic suspend_port(input byte unsigned port_number,
                              output bit ok);
    logic [31:0] data[$];
    host.control_request(1,{16'd0,8'd0,port_number,16'd2,16'h0323},64,data,ok);
  endtask

  task automatic resume_port(input byte unsigned port_number,
                             output bit ok);
    logic [31:0] data[$];
    host.control_request(1,{16'd0,8'd0,port_number,16'd2,16'h0123},64,data,ok);
  endtask

  task automatic read_port(input byte unsigned port_number,
                           output logic [31:0] data[$], output bit ok);
    host.control_request(1,{16'd4,8'd0,port_number,16'd0,16'h00a3},64,data,ok);
  endtask

  task automatic acknowledge_resume(input byte unsigned port_number,
                                    output bit ok);
    logic [31:0] data[$];
    host.control_request(1,{16'd0,8'd0,port_number,16'd18,16'h0123},64,data,ok);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Hub port wake and status interrupt

See [Report USB hub port wake on the status interrupt endpoint](hub_status_interrupt.md). Runtime qualification remains NOT_RUN.

## Downstream reset and port disable

See [Implement USB hub downstream reset and port disable](hub_port_reset.md). Runtime qualification remains NOT_RUN.

## Downstream hot plug and speed detection

See [Detect USB hub port attachment and speed](hub_hot_plug.md). Runtime qualification remains NOT_RUN.

## Global hub resume and downstream wake

See [Propagate USB hub global resume and downstream wake](hub_global_resume.md). Runtime qualification remains NOT_RUN.
