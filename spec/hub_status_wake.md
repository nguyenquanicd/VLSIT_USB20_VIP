# Remote wake on a USB hub status change

Enable global hub resume and the appropriate full-speed or high-speed suspend handling. Configure the hub and arm DEVICE_REMOTE_WAKEUP. Use the existing root-host remote wake wait routine for that upstream speed. A hub can wake the host on its own status change while the upstream link is suspended.

| Local event | Status reported after wake |
|---|---|
| Qualified attachment or detach | Port connection status and C_PORT_CONNECTION. |
| Local power loss or return on a configured self-powered hub | Hub local power status and C_HUB_LOCAL_POWER. Existing port power rules apply. |
| Change in effective over-current condition | Hub or per-port over-current status and change latches according to the configured reporting mode and protection groups. |
| Port reset completion, enable error or selective resume completion | The corresponding port change latch and port bit in the status interrupt bitmap. |

The hub queues a wake request when a status transition occurs in suspend. It waits for a valid idle line and the 5 ms idle minimum, then uses the existing 2 ms upstream K source. The controlling host or hub takes over the resume duration. Bursts of status transitions share a wake notification, and status bits retain their normal acknowledgment semantics. Clearing the underlying status latch remains an EP0 host action after resume.

The wake signal does not identify a downstream wake source for a locally generated event. Existing selectively suspended ports therefore retain their selective state. Keep the host's SOFs running after resume. Read `hub_status_wake_signals` on the responder for the number of local status pulses since fixture reset. The example powers the port and arms remote wake before attaching the device while the hub is suspended.

This uses the digital power and connection model. Analog current sensing and electrical characterization remain separate. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 7.1.7.7, 11.5.1.3, 11.9 and 11.12.

~~~systemverilog

  logic hs_clk,fs_clk,rst_n,attached;
  tri up_dp,up_dm,dn_dp,dn_dm;
  wire hp,hm,he,dp_out,dm_out,oe;
  usb20_if host(hs_clk,rst_n);
  usb20_responder_if hub(hs_clk,rst_n,up_dp,up_dm,hp,hm,he);
  usb20_tt_port #(.PORT_NO(1),.DETECT_CONNECTION(1))
      port1(hub,fs_clk,dn_dp,dn_dm,dp_out,dm_out,oe);

  assign host.dp_in=up_dp;
  assign host.dm_in=up_dm;
  assign up_dp=host.oe?host.dp_out:1'bz;
  assign up_dm=host.oe?host.dm_out:1'bz;
  assign up_dp=he?hp:1'bz;
  assign up_dm=he?hm:1'bz;
  assign (weak1,weak0) up_dp=host.hs_full_speed_term || hub.hs_full_speed_term;
  assign (weak1,weak0) up_dm=1'b0;
  assign dn_dp=oe?dp_out:1'bz;
  assign dn_dm=oe?dm_out:1'bz;
  assign (weak1,weak0) dn_dp=attached && hub.port_vbus[1];
  assign (weak1,weak0) dn_dm=1'b0;

  task automatic set_up();
    logic [31:0] descriptor[$];
    descriptor='{9,8'h29,1,8'h09,0,0,0,0,8'hff};
    host.high_speed=1;
    hub.high_speed=1;
    hub.split_hub=1;
    hub.hub_address=1;
    hub.hs_suspend_enable=1;
    hub.hub_global_resume_enable=1;
    hub.remote_wakeup_capable=1;
    hub.self_powered=1;
    if(!hub.configure_hub_status(1,descriptor,1)) $fatal(1,"Hub descriptor rejected");
    hub.serve();
  endtask

  // Configure the hub, arm DEVICE_REMOTE_WAKEUP and power port 1 first.
  task automatic wait_for_plug_wake(output int unsigned status);
    fork
      host.hs_wait_remote_wakeup(10ms,20ms,100,status);
      begin
        #4ms;
        attached=1;
      end
    join
  endtask

  task automatic overcurrent(input bit active,output bit ok);
    ok=hub.set_hub_overcurrent(1,active);
  endtask

  task automatic lose_local_power(output bit ok);
    ok=hub.set_hub_local_power_lost(1);
  endtask

~~~


Runtime qualification remains NOT_RUN.
