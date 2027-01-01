# USB configuration discovery

Start with a reset device at address zero and reserve an unused address from 1 through 127. Give the host exclusive link ownership. Pass the SET_ADDRESS recovery interval in link ticks. The responder needs a device descriptor with bNumConfigurations matching its consecutive add_configuration indices starting at zero. Register those same descriptors separately in the passive monitor.

The legacy enumerate_device reads only index zero. The enumerate_configurations service reads the initial eight bytes, assigns the address, reads the full device descriptor and requests each configuration twice, first for its nine-byte header and then for wTotalLength bytes. The second header must match the first. Every nonzero bConfigurationValue must be unique. The host installs the complete interface map only after the last descriptor passes the interface parser.

| select_first | select_value | Outcome |
|---|---|---|
| 0 | 0 | Stay addressed for later selection |
| 0 | 1–255 | Select a registered value |
| 1 | 0 | Select the value from descriptor index zero |
| 1 | 1–255 | Reject before any bus traffic |

The descriptors queue contains concatenated configuration bytes. For index i, sum lengths before i to find its offset and use values[i] for selection. A failure during discovery preserves the completed prefix in these queues. After SET_ADDRESS succeeds the prior address cache is cleared and bulk endpoints stay disabled until configuration. Reset the device before starting a new enumeration.

Use select_configuration with the EP0 packet size from device_desc[7] to switch configurations or pass zero to unconfigure. A successful SET_CONFIGURATION resets bulk state and restores alternate setting zero even on reselection. GET_CONFIGURATION then reads back the selected value.

| Status | Meaning |
|---|---|
| 0 | Requested operation completed |
| 1 | Invalid arguments or unknown selection. A completed inventory remains available for another selection |
| 2 | Control transfer failed before readback |
| 3 | Descriptor malformed, inconsistent or duplicate |
| 4 | Readback failed or disagreed after SET_CONFIGURATION. Host state reflects the acknowledged SET. Reconcile before endpoint traffic |

Devices with both FS and HS profiles can register [speed-aware descriptors](dual_speed_descriptors.md).

Use [localized string descriptors](localized_strings.md) for LANGID-based discovery and optional host updates to registered strings.

## UVM example

Discover without activating, then select the last advertised value.

~~~systemverilog
  import usb20_vip_pkg::*;
  task automatic setup(usb20_agent agent, int unsigned recovery_ticks);
    usb20_enumerate_configurations_seq scan=new();
    usb20_select_configuration_seq sel=new();
    scan.command.p_new_addr=7;
    scan.command.p_recovery_ticks=recovery_ticks;
    scan.command.p_select_value=0;
    scan.start(agent.sequencer);
    if(scan.command.p_status!=0) return;
    sel.command.p_addr=7;
    sel.command.p_mps=scan.command.p_device_desc[7];
    sel.command.p_value=scan.command.p_values[$];
    sel.start(agent.sequencer);
    if(sel.command.p_status!=0) $error("Configuration selection failed");
  endtask
~~~

Implementation only. Simulation, independent DUT qualification and coverage remain pending.

## Full-speed remote wakeup

See [Support device initiated USB remote wakeup on direct full speed links](fs_remote_wakeup.md). Runtime qualification remains NOT_RUN.
