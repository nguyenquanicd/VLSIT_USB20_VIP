# Full-speed suspend and resume

Use fs_suspend_resume or usb20_fs_suspend_resume_seq on a directly connected full-speed link with a 12 MHz bit reference. Configure fs_suspend_enable on the responder before starting serve. Connect the resolved line inputs and provide the normal full-speed idle J state through the harness. Budget the UVM watchdog for idle, the full resume interval and recovery.

The host releases the bus for at least quiet_time, which must be at least 3 ms. Activity during the idle wait returns status 2. The host then drives K for at least resume_time, which must be at least 20 ms, and ends with two low-speed bit times of SE0 and one low-speed bit time of J. It emits SOF at one-millisecond intervals for ten recovery frames before returning. Pass first_frame as the first SOF number modulo 2048.

The responder marks fs_suspended after 3 ms of continuous idle J. It suspends packet processing until it recognizes K followed by the full-speed resume EOP and J. Track fs_suspends and fs_resumes. Address, configuration, queued endpoint data and data toggle state persist across this signaling. Continue to use rst_n for a device reset. Inspect the responder counters independently of the host command status.

Status 0 indicates the host signaling completed. Status 1 denotes invalid parameters or host settings. Status 4 denotes an interface reset during a direct call. The UVM watchdog can also abort an item. This service covers direct full-speed host-initiated resume. Hub propagation, high-speed return and device remote wakeup require separate handling. See [USB 2.0, sections 7.1.7.6 and 7.1.7.7](https://sinelab.net/pdf/usb-20-specification.pdf#page=183).

~~~systemverilog
  import usb20_vip_pkg::*;
  task automatic example(usb20_agent agent,usb20_cfg cfg,virtual usb20_responder_if peer);
    usb20_fs_suspend_resume_seq seq=new();
    cfg.max_cycles=600000;
    peer.fs_suspend_enable=1;
    seq.command.p_quiet_time=4ms;
    seq.command.p_resume_time=20ms;
    seq.command.p_first_frame=200;
    seq.start(agent.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.

## Full-speed remote wakeup

See [Support device initiated USB remote wakeup on direct full speed links](fs_remote_wakeup.md). Runtime qualification remains NOT_RUN.

## High-speed suspend and resume

See [Suspend and resume direct USB High-speed links without retraining](hs_suspend_resume.md). Runtime qualification remains NOT_RUN.
