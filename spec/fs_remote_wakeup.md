# Device-initiated full-speed remote wakeup

Use a direct full-speed link with a 12 MHz bit clock. Resolve the data pins so host and device can drive the same K state during takeover. Enable fs_suspend_enable on the responder. Install a configuration that advertises remote wakeup in bmAttributes through add_configuration. With manually installed descriptors set remote_wakeup_capable to match the selected configuration.

Enumerate and select the configuration. Send device SET_FEATURE with wValue DEVICE_REMOTE_WAKEUP (1) and zero wIndex and wLength. The responder updates permission on the acknowledged status stage. Device GET_STATUS reports the permission in bit 1. CLEAR_FEATURE, configuration changes and reset clear it. self_powered supplies GET_STATUS bit 0.

Stop regular SOF traffic and start fs_wait_remote_wakeup or usb20_fs_wait_remote_wakeup_seq while the bus is idle J. Set wait_time long enough for the device's idle qualification and set resume_time to at least 20 ms. In parallel, invoke fs_request_remote_wakeup on the responder after at least 5 ms of observed idle J. Pass a K pulse duration between 1 and 15 ms. Status 2 on the device means the request is currently ineligible. Status 1 denotes invalid duration. Status 4 denotes reset.

The host takes over after a continuous K sample window, then uses the same EOP and ten recovery SOFs as host-initiated resume. Host status 2 means unexpected bus activity, status 3 means the detection deadline expired, and status 4 means reset. Size the host driver watchdog for detection, resume and recovery. Count completed device pulses with fs_wakeup_signals and completed link resumes with fs_resumes.

The example assumes endpoint 0 has enabled remote wakeup, the link is idle and the UVM watchdog covers the entire call. This implementation covers one direct full-speed port. See [USB 2.0, sections 7.1.7.7 and 9.4](https://sinelab.net/pdf/usb-20-specification.pdf#page=183).

~~~systemverilog
  import usb20_vip_pkg::*;
  task automatic wake_exchange(usb20_agent agent,virtual usb20_responder_if peer);
    usb20_fs_wait_remote_wakeup_seq wait_wake=new();
    int unsigned device_status;
    wait_wake.command.p_wait_time=9ms;
    wait_wake.command.p_resume_time=20ms;
    wait_wake.command.p_first_frame=100;
    fork
      wait_wake.start(agent.sequencer);
      begin
        #(6ms);
        peer.fs_request_remote_wakeup(2ms,device_status);
        if(device_status) $error("Remote wakeup rejected");
      end
    join
  endtask
~~~


Runtime qualification remains NOT_RUN.

## High-speed remote wakeup

See [Support device initiated remote wakeup on direct USB High-speed links](hs_remote_wakeup.md). Runtime qualification remains NOT_RUN.
