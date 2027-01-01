# Host control and recovery of USB 2.0 transaction translators

Use hub_tt_control on usb20_if or usb20_hub_tt_control_seq on an exclusively owned high-speed link to a configured hub. Use the shared TT index 1 for a single-TT hub or the physical downstream port index for a multiple-TT hub. Perform recovery at a scheduling boundary. Review calendar entries referring to a cleared or reset translator before issuing more complete splits.

| Action | Host behavior |
| --- | --- |
| TT_CLEAR_BUFFER | Sends CLEAR_TT_BUFFER for one control or bulk endpoint. Supply the device address, endpoint, endpoint type (0 for control or 2 for bulk), and direction. |
| TT_STOP | Stops the selected translator. |
| TT_GET_STATE | Requests raw diagnostic bytes from a stopped translator. Supply snapshot_length of at least four bytes. |
| TT_RESET | Resets the selected translator and reopens it for new splits. |
| TT_RECOVER | Stops the translator, optionally reads a snapshot, then resets it. Leave snapshot_length zero to skip the read. A failed snapshot does not prevent the reset attempt. A failed STOP ends the command. |

```systemverilog
import usb20_vip_pkg::*;
import usb20_service_types::*;

task automatic recover_tt(usb20_agent agent);
  usb20_hub_tt_control_seq seq=new();
  seq.command.p_action=TT_RECOVER;
  seq.command.p_request.hub_addr=2;
  seq.command.p_request.tt_index=1;
  seq.command.p_request.shared=1;
  seq.command.p_request.snapshot_length=17;
  seq.start(agent.sequencer);
endtask
```

Inspect p_result for the completed control stages and p_snapshot for the raw diagnostic bytes. Status 0 means the requested actions completed. Status 1 rejects the settings, 2 reports a failed clear or stop, 3 reports a failed or incomplete snapshot, and 4 reports a failed reset. If snapshot and reset both fail, status is 4. For UVM inspect the driver completion status for reset or watchdog interruption. The vendor-specific snapshot body stays opaque. The VIP responder's versioned format is documented in [hub TT recovery](hub_tt_recovery.md).

See [USB 2.0 CLEAR_TT_BUFFER](https://eater.net/downloads/usb_20.pdf#page=452) and [GET_TT_STATE](https://eater.net/downloads/usb_20.pdf#page=460).

Runtime qualification remains NOT_RUN.
