# Global USB hub suspend, resume and downstream wake

Enable `hub_global_resume_enable` along with `split_hub`, `high_speed` and `hs_suspend_enable` on the responder. The upstream link uses high-speed packet mode and the same resolved suspended J termination as a direct high-speed responder. Attach full-speed or low-speed digital ports with their own bit clocks and idle bias. Keep those clocks running through suspend.

| Event | Behavior |
|---|---|
| Host suspends the upstream link | The hub pauses translator service and leaves downstream links idle so devices enter suspend. Port power, attachment and selective suspend state remain in place. |
| Host sends valid upstream resume | The hub drives K on eligible downstream ports while upstream K is present. At the valid upstream end of resume, it drives two low-speed bit times of SE0 and one of J on each resumed port. |
| An enabled downstream device drives wake K while the hub is suspended | Qualify K for 2.5 µs, drive K upstream for 2 ms and use the same downstream resume path. The host takes over upstream resume timing. |
| A selectively suspended downstream device initiates the global wake | Include the initiating port with the otherwise eligible ports. Clear its selective suspend at the end of signaling and report C_PORT_SUSPEND. Other selectively suspended ports stay suspended. |

Before accepting downstream wake, configure the hub for remote wakeup and set DEVICE_REMOTE_WAKEUP. The attached device must also be armed according to its own capability and configuration. The host can use `hs_wait_remote_wakeup` to listen and take over, or `hs_suspend_resume` for host-initiated signaling. Keep the normal upstream SOF cadence active during recovery. Each resumed port gates translated data for 10 ms after its own end-of-resume sequence.

A translator transaction still active when global suspend starts is canceled and can be reissued after recovery. Valid host software normally drains outstanding transfers before suspending. Ports whose local resume was already in progress may finish that signaling independently. A high-speed upstream hub can resume full-speed or low-speed downstream ports and high-speed ports using the optional repeater wrapper. Full-speed upstream hubs use the companion cascaded global wake path. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 7.1.7.7, 11.5.1 and 11.9.

~~~systemverilog

  logic hs_clk,fs_clk,ls_clk,rst_n;
  tri dp,dm,fs_dp,fs_dm,ls_dp,ls_dm;
  wire hp,hm,he,fp,fm,fe,lp,lm,le;

  usb20_if host(hs_clk,rst_n);
  usb20_responder_if hub(hs_clk,rst_n,dp,dm,hp,hm,he);
  usb20_tt_port #(.PORT_NO(1)) full_port(hub,fs_clk,fs_dp,fs_dm,fp,fm,fe);
  usb20_tt_port #(.PORT_NO(2),.LOW_SPEED(1)) low_port(hub,ls_clk,ls_dp,ls_dm,lp,lm,le);
  assign host.dp_in=dp;
  assign host.dm_in=dm;
  assign dp=host.oe?host.dp_out:1'bz;
  assign dm=host.oe?host.dm_out:1'bz;
  assign dp=he?hp:1'bz;
  assign dm=he?hm:1'bz;
  assign (weak1,weak0) dp=host.hs_full_speed_term || hub.hs_full_speed_term;
  pulldown(dm);
  assign fs_dp=fe?fp:1'bz;
  assign fs_dm=fe?fm:1'bz;
  assign ls_dp=le?lp:1'bz;
  assign ls_dm=le?lm:1'bz;
  pullup(fs_dp);
  pullup(ls_dm);
  pulldown(fs_dm);
  pulldown(ls_dp);

  task automatic start_hub();
    host.high_speed=1;
    hub.high_speed=1;
    hub.split_hub=1;
    hub.hs_suspend_enable=1;
    hub.hub_global_resume_enable=1;
    hub.remote_wakeup_capable=1;
    hub.serve();
  endtask

  task automatic resume_global(output int unsigned status);
    host.hs_suspend_resume(7ms,20ms,10,status);
  endtask

  task automatic wait_downstream_wake(output int unsigned status);
    host.hs_wait_remote_wakeup(10ms,20ms,20,status);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## High-speed downstream repeater ports

See [Add negotiated high-speed USB downstream repeater ports](hub_hs_port.md). Runtime qualification remains NOT_RUN.

## Cascaded full-speed hub global wake

See [Relay global resume through cascaded full-speed USB hubs](hub_fs_global_wake.md). Runtime qualification remains NOT_RUN.

## Hub status change remote wake

See [Wake suspended USB hubs on local status changes](hub_status_wake.md). Runtime qualification remains NOT_RUN.
