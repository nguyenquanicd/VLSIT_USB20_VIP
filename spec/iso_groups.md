# High bandwidth isochronous endpoints

Reference: [USB 2.0 section 5.9.2](https://sinelab.net/pdf/usb-20-specification.pdf#page=85). Use direct high-speed endpoints on run_periodic, mixed_calendar or hub_calendar. Configure the active device address and matching endpoint directions on both links before traffic. The responder must have the endpoint enabled and marked ISO. Reconfigure when changing endpoint geometry. Calling configure_iso with zero size and zero transactions removes the override. Unconfigured endpoints use the existing single-transaction path.

The size is the per-transaction payload limit in bytes, up to 1024. Two transactions require at least 513 bytes of capacity per transaction and three require at least 683. The host budgets the maximum group before starting. Use one periodic descriptor per endpoint direction. For IN, queue one entire group per packet object on the responder. For OUT, pass the entire group in bytes. Keep every entry in the range 0 through 255. The sender selects the smallest transaction count that fits the actual payload, including a single zero-length transaction for an empty group.

IN PIDs count down to DATA0. OUT uses MDATA on intermediate packets and a final PID indicating the group size. The host reports the last PID in response on success. An invalid or incomplete IN group returns no bytes and increments missed. On OUT the responder publishes one complete request with count equal to the transaction count and code equal to the final PID. There is no acknowledgement or automatic replay. The next SOF discards incomplete groups. Inspect iso_errors by endpoint on the responder.

The example assumes address 5 is active, high speed is selected, and the watchdog covers two microframes. It also sends a zero-length bulk OUT on endpoint 1.

~~~systemverilog
  import usb20_vip_pkg::*;
  task automatic example(virtual usb20_if host,virtual usb20_responder_if dev,usb20_agent agent);
    usb20_mixed_calendar_seq s=new();
    usb20_service_types::periodic_ep ep;
    usb20_responder_pkg::packet sample=new();
    dev.iso_in[3]=1; dev.iso_out[4]=1;
    if(!host.configure_iso(5,3,1,1024,3) || !host.configure_iso(5,4,0,1024,3)) return;
    if(!dev.link.configure_iso(5,3,1,1024,3) || !dev.link.configure_iso(5,4,0,1024,3)) return;
    sample.id=3;
    repeat(2100) sample.data.push_back(42);
    if(!dev.try_post_in(sample)) return;
    ep.addr=5; ep.ep=3; ep.period=2; ep.phase=0; ep.read_dir=1; ep.iso=1;
    s.command.p_schedule.push_back(ep);
    ep.ep=4; ep.phase=1; ep.read_dir=0; ep.bytes=sample.data;
    s.command.p_schedule.push_back(ep);
    s.command.p_frames=2; s.command.p_ticks_per_slot=60000;
    s.command.p_addresses='{5}; s.command.p_endpoints='{1};
    s.command.p_reads='{0}; s.command.p_sizes='{512};
    s.command.p_lengths='{0}; s.command.p_zlps='{0};
    s.start(agent.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.

## High bandwidth interrupt

See [Schedule high bandwidth USB interrupt traffic with persistent data toggles](interrupt_slots.md). Runtime qualification remains NOT_RUN.
