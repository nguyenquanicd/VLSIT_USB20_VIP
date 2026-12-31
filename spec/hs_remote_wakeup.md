# High-speed remote wakeup

Enable High-speed operation and `hs_suspend_enable` on the responder. Use a direct link with resolved signaling and the termination indications described in the High-speed suspend procedure. Advertise remote wakeup for the selected configuration and complete SET_FEATURE DEVICE_REMOTE_WAKEUP before suspending.

After the last High-speed traffic, start `hs_wait_remote_wakeup` or `usb20_hs_wait_remote_wakeup_seq` on the host while the bus is idle. The host enters the Full-Speed termination interval while waiting. After the device has observed at least five milliseconds of idle spanning the normal SE0-to-J termination change, call `hs_request_remote_wakeup` with a K pulse from one through fifteen milliseconds. Cleared remote-wakeup permission or an ineligible link state rejects the request.

The host qualifies a continuous K and takes over the same resolved line state. It drives K for at least twenty milliseconds, ends resume through SE0 and sends 80 High-speed recovery microframe SOFs. There is no J tail. Host status 2 indicates unexpected signaling, 3 indicates the wake detection deadline expired and 4 indicates reset. The responder counts completed device pulses in `hs_wakeup_signals` and recovered links in `hs_resumes`.

The example assumes enumeration and remote-wakeup enable have already completed, the link is idle at High-speed, and a 480 MHz reference clock is available. Set the watchdog above the combined detection, signaling and recovery interval. Hub propagation is separate. See [USB 2.0 section 7.1.7.7](https://www.alsa-project.org/files/pub/manuals/usb/usb_20.pdf#page=184).


~~~systemverilog

  import usb20_vip_pkg::*;
  logic clk,rst_n;
  tri dp,dm;
  wire peer_dp,peer_dm,peer_oe;
  usb20_if host(clk,rst_n);
  usb20_responder_if peer(clk,rst_n,dp,dm,peer_dp,peer_dm,peer_oe);
  assign host.dp_in=dp;
  assign host.dm_in=dm;
  assign dp=host.oe?host.dp_out:1'bz;
  assign dm=host.oe?host.dm_out:1'bz;
  assign dp=peer_oe?peer_dp:1'bz;
  assign dm=peer_oe?peer_dm:1'bz;
  assign (weak1,weak0) dp=peer.hs_full_speed_term;
  pulldown(dm);
  task automatic resume_host(usb20_agent agent,usb20_cfg cfg);
    usb20_hs_wait_remote_wakeup_seq seq=new();
    host.high_speed=1;
    peer.high_speed=1;
    peer.hs_suspend_enable=1;
    cfg.max_cycles=21000000;
    seq.command.p_wait_time=9ms;
    seq.command.p_resume_time=20ms;
    seq.command.p_first_frame=200;
    fork
      seq.start(agent.sequencer);
      begin
        int unsigned device_status;
        #6500us;
        peer.hs_request_remote_wakeup(2ms,device_status);
      end
    join
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Downstream selective suspend and host resume

See [Implement USB hub selective suspend and host resume](hub_port_suspend.md). Runtime qualification remains NOT_RUN.

## Global hub resume and downstream wake

See [Propagate USB hub global resume and downstream wake](hub_global_resume.md). Runtime qualification remains NOT_RUN.
