# Global suspend and resume through full-speed USB hubs

Enable `fs_repeater_enable`, `fs_suspend_enable` and `hub_global_resume_enable` on each full-speed hub. Use `usb20_fs_hub_port` to connect one hub to another. The inter-hub segment combines the child hub's controller drive and repeater return drive as one downstream source for the parent. Use full-speed idle bias on inter-hub segments and the appropriate low-speed idle bias on any downstream low-speed device. Keep the per-segment clocks running. Before suspension, enumerate each device and enable DEVICE_REMOTE_WAKEUP on the hubs and the source device.

| Event | Behavior |
|---|---|
| Host stops its SOF cadence | The hub enters suspend after 3 ms at idle. Connected enabled devices see idle and can enter suspend in turn. Connection and power state are retained. |
| Host sends resume K | Each suspended hub reflects K onto eligible downstream ports. The full-speed host controls the upstream duration. A qualifying end of resume is repeated downstream with the appropriate physical polarity and low-speed EOP duration. |
| A downstream device initiates wake | Each suspended intermediate hub filters K for 2.5 µs, relays K upstream for 2 ms and reflects the resulting resume toward its enabled downstream ports. The host, or an awake hub controlling a selectively suspended segment, takes over the resume duration. |
| Global resume with a selectively suspended port | Keep the port suspended unless it initiated the relayed wake. In that case, resume it and latch C_PORT_SUSPEND on completion. |

After resume, host SOFs keep the tree awake and start a fresh repeater frame lock. Allow the 10 ms data recovery interval before accessing resumed devices. An interrupted translator operation can be reissued after recovery. In the example, `fs_wait_remote_wakeup` starts before the endpoint initiates wake. The two hub ports must have completed their normal reset and enable sequence.

The cascade uses digital pin levels and explicit drive direction. A suspended hub can also raise upstream wake on its own connection and power status changes. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 7.1.7.7, 11.1.2.2 and 11.9.

~~~systemverilog

  logic fs_clk,rst_n;
  tri root_dp,root_dm,branch_dp,branch_dm,leaf_dp,leaf_dm;
  wire ad,am,ae,bd,bm,be,ld,lm,le;
  wire a_down_dp,a_down_dm,a_down_oe,a_up_dp,a_up_dm,a_up_oe;
  wire b_down_dp,b_down_dm,b_down_oe,b_up_dp,b_up_dm,b_up_oe;

  usb20_if host(fs_clk,rst_n);
  usb20_responder_if hub_a(fs_clk,rst_n,root_dp,root_dm,ad,am,ae);
  usb20_responder_if hub_b(fs_clk,rst_n,branch_dp,branch_dm,bd,bm,be);
  usb20_responder_if leaf(fs_clk,rst_n,leaf_dp,leaf_dm,ld,lm,le);
  usb20_fs_hub_port #(.PORT_NO(1)) branch_port(
    .hub(hub_a),.fs_bit_clk(fs_clk),
    .upstream_dp(host.dp_out),.upstream_dm(host.dm_out),.upstream_oe(host.oe),
    .device_dp(branch_dp),.device_dm(branch_dm),.device_oe(be || b_up_oe),
    .down_dp(a_down_dp),.down_dm(a_down_dm),.down_oe(a_down_oe),
    .return_dp(a_up_dp),.return_dm(a_up_dm),.return_oe(a_up_oe)
  );
  usb20_fs_hub_port #(.PORT_NO(1)) leaf_port(
    .hub(hub_b),.fs_bit_clk(fs_clk),
    .upstream_dp(a_down_dp),.upstream_dm(a_down_dm),.upstream_oe(a_down_oe),
    .device_dp(leaf_dp),.device_dm(leaf_dm),.device_oe(le),
    .down_dp(b_down_dp),.down_dm(b_down_dm),.down_oe(b_down_oe),
    .return_dp(b_up_dp),.return_dm(b_up_dm),.return_oe(b_up_oe)
  );
  assign host.dp_in=root_dp;
  assign host.dm_in=root_dm;
  assign root_dp=host.oe?host.dp_out:1'bz;
  assign root_dm=host.oe?host.dm_out:1'bz;
  assign root_dp=ae?ad:1'bz;
  assign root_dm=ae?am:1'bz;
  assign root_dp=a_up_oe?a_up_dp:1'bz;
  assign root_dm=a_up_oe?a_up_dm:1'bz;
  assign branch_dp=a_down_oe?a_down_dp:1'bz;
  assign branch_dm=a_down_oe?a_down_dm:1'bz;
  assign branch_dp=be?bd:1'bz;
  assign branch_dm=be?bm:1'bz;
  assign branch_dp=b_up_oe?b_up_dp:1'bz;
  assign branch_dm=b_up_oe?b_up_dm:1'bz;
  assign leaf_dp=b_down_oe?b_down_dp:1'bz;
  assign leaf_dm=b_down_oe?b_down_dm:1'bz;
  assign leaf_dp=le?ld:1'bz;
  assign leaf_dm=le?lm:1'bz;
  pullup(root_dp);
  pullup(branch_dp);
  pullup(leaf_dp);
  pulldown(root_dm);
  pulldown(branch_dm);
  pulldown(leaf_dm);

  task automatic start_chain();
    hub_a.fs_repeater_enable=1;
    hub_a.fs_suspend_enable=1;
    hub_a.fs_bus_reset_enable=1;
    hub_a.hub_global_resume_enable=1;
    hub_a.remote_wakeup_capable=1;
    hub_a.hub_address=1;
    hub_b.fs_repeater_enable=1;
    hub_b.fs_suspend_enable=1;
    hub_b.fs_bus_reset_enable=1;
    hub_b.hub_global_resume_enable=1;
    hub_b.remote_wakeup_capable=1;
    hub_b.hub_address=2;
    leaf.fs_suspend_enable=1;
    leaf.fs_bus_reset_enable=1;
    leaf.remote_wakeup_capable=1;
    fork
      hub_a.serve();
      hub_b.serve();
      leaf.serve();
    join
  endtask

  // Complete enumeration and arm DEVICE_REMOTE_WAKEUP on each device first.
  task automatic wait_leaf_wake(output int unsigned status);
    host.fs_wait_remote_wakeup(12ms,20ms,100,status);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Hub status change remote wake

See [Wake suspended USB hubs on local status changes](hub_status_wake.md). Runtime qualification remains NOT_RUN.
