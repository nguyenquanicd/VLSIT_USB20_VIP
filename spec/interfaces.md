# USB interface selection

Use a separate configuration descriptor byte queue for each configuration. Supply one unsigned octet per 32-bit word. The layout follows [USB 2.0 chapter 9](https://eater.net/downloads/usb_20.pdf#page=287).

* Call responder add_configuration(index, bytes) before configuring the device. The descriptor index used for GET_DESCRIPTOR is distinct from bConfigurationValue. Register each index and value once. Supply the device descriptor separately with the matching configuration count.
* enumerate_device reads and registers configuration index zero on the host. For manual enumeration call register_configuration(address, bytes) on the host before SET_CONFIGURATION. Register additional descriptors before selecting them.
* Call register_configuration(address, bytes) separately on the passive monitor before it observes SET_CONFIGURATION. Registered addresses use the selected bulk endpoint masks. Other addresses retain the static bulk masks.
* Each registration returns zero on failure. The parser checks lengths, interface numbering, default settings, endpoint counts, direction and ownership. Different settings of one interface can reuse the same endpoint. It skips class-specific records. It supports EP0 control and nonzero bulk, interrupt and isochronous endpoints. Supply speed-appropriate packet sizes and scheduling separately.

## Selecting an alternate setting

The example assumes device address 2, interface 1, alternate setting 3 and a 64-byte control pipe. Status 0 means success, 1 means invalid input or unavailable host mapping and 2 indicates a failed transfer or invalid response. The raw control_request API also allows negative requests.

~~~systemverilog
  import usb20_vip_pkg::*;
  task automatic alt(usb20_agent agent);
    usb20_select_interface_seq s=new();
    usb20_get_interface_seq g=new();
    s.command.p_addr=2; s.command.p_number=1;
    s.command.p_setting=3; s.command.p_mps=64;
    s.start(agent.sequencer);
    if(s.command.p_status) return;
    g.command.p_addr=2; g.command.p_number=1; g.command.p_mps=64;
    g.start(agent.sequencer);
    if(!g.command.p_status) $display("Selected %0d",g.command.p_setting);
  endtask
~~~

The responder stages SET_INTERFACE until ACK of the DATA1 status packet. A superseding SETUP discards pending changes. GET_INTERFACE reads the committed setting. Unknown selections stall EP0. Reconfiguration selects setting zero on all interfaces. Configuration zero disables mapped non-control endpoints.

SET_INTERFACE resets toggle and halt state on both the old and the new endpoint sets, including a repeat selection. Host PING state resets for those OUT endpoints. The responder discards pending IN data for affected endpoints. Drain accepted OUT data before reusing the queue for a new stream. Other interfaces retain their state. Application-controlled stall injection, queue limits and PING busy flags remain under testbench control. Stop periodic work on affected endpoints before switching and schedule the new endpoints after completion.

Implementation only. Functional qualification is pending.

## Configuration discovery

See [enumeration](enumeration.md) for descriptor inventory, deferred selection, switching by value and unconfiguration with readback.

## Bulk scheduling

See [Schedule direct USB bulk pipes round robin with independent retries](bulk_round_robin.md). Runtime qualification remains NOT_RUN.

## High-speed suspend and resume

See [Suspend and resume direct USB High-speed links without retraining](hs_suspend_resume.md). Runtime qualification remains NOT_RUN.

## High-speed remote wakeup

See [Support device initiated remote wakeup on direct USB High-speed links](hs_remote_wakeup.md). Runtime qualification remains NOT_RUN.

## Isochronous synchronization

See [SYNCH_FRAME](synch_frame.md) for implicit isochronous pattern alignment at classic frame boundaries.
