# High-speed suspend and resume

Call `hs_suspend_resume` or run `usb20_hs_suspend_resume_seq` immediately after active traffic on a direct High-speed link. Configure both endpoints for High-speed and enable `hs_suspend_enable` on the responder. Keep the High-speed bit clocks running. Resolve the pins and apply the suspended J state using the endpoint's `hs_full_speed_term` indication, as in the example. That indication is a digital harness control for the Full-Speed termination interval.

The device enters suspend after three milliseconds of continuous High-speed idle. It then enables the Full-Speed termination indication and pauses packet service. The host waits at least 3.125 ms and requires the resolved bus to settle at J without traffic before starting resume. It drives K for at least 20 ms and transitions to High-speed idle through SE0 without a J tail. The responder releases its Full-Speed termination indication on qualified K to SE0 and restarts packet service after the end-of-resume interval. Its address, configuration, queued endpoint data and toggles persist.

The host then emits one SOF per 125 microseconds for 80 microframes. Its frame number advances every eight microframes modulo 2048. This supplies the ten-millisecond recovery interval before another transaction. Status 0 means signaling completed, 1 means invalid setup or parameters, 2 means an invalid idle wait and 4 means reset. The responder exposes `hs_suspended`, `hs_suspends` and `hs_resumes` independently. Set the watchdog to cover the entire operation.

Use the Full-Speed APIs on Full-Speed links. A direct High-Speed link also supports device-initiated wakeup through a separate service. Hub propagation requires a separate topology. Use an electrical harness for analog signaling and termination measurements. See [USB 2.0 sections 7.1.7.6 and 7.1.7.7](https://www.alsa-project.org/files/pub/datasheets/usb/usb_20.pdf#page=183).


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
    usb20_hs_suspend_resume_seq seq=new();
    host.high_speed=1;
    peer.high_speed=1;
    peer.hs_suspend_enable=1;
    cfg.max_cycles=18000000;
    seq.command.p_quiet_time=4ms;
    seq.command.p_resume_time=20ms;
    seq.command.p_first_frame=200;
    seq.start(agent.sequencer);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## High-speed remote wakeup

See [Support device initiated remote wakeup on direct USB High-speed links](hs_remote_wakeup.md). Runtime qualification remains NOT_RUN.

## Global hub resume and downstream wake

See [Propagate USB hub global resume and downstream wake](hub_global_resume.md). Runtime qualification remains NOT_RUN.
