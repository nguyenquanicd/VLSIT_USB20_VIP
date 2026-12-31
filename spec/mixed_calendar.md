# Mixed direct host calendar

Use usb20_mixed_calendar_seq or mixed_calendar with one host and one bus speed. Supply the [bulk layout](bulk_round_robin.md) and at least one bulk pipe. Pass periodic descriptors as for run_periodic. Each address, endpoint and direction must be unique across both lists. Use nonzero periods and phases smaller than their periods.

Each slot starts with SOF. The frames argument counts FS frames or HS microframes, starting at zero. Due interrupt and single-transaction isochronous endpoints go first in descriptor order. Inspect response, missed and bytes on each descriptor. Interrupt IN advances on matching data and OUT advances on ACK or high-speed NYET.

The remaining budget admits at most one visit per pending bulk pipe per slot. Admission reserves the maximum packet cost plus a possible high-speed OUT PING. The next slot resumes after the last attempted pipe. Retry attempts wait until a later slot. Periodic service continues through the requested slot count after bulk completion.

Each slots_used entry gives the zero-based slot of the corresponding bulk history and owners entry. Code 100 indicates a pipe still pending at calendar end. Other codes follow bulk_round_robin. The first terminal bulk error takes precedence over 100. Only use returned toggles for pipes actually attempted.

Timing uses estimated transaction costs. A stalled peer or receive timeout can extend a slot. Size capture_timeout and the outer watchdog accordingly. Use split_calendar separately for hub translation.

~~~systemverilog
  import usb20_vip_pkg::*;
  task automatic example(usb20_agent agent);
    usb20_mixed_calendar_seq s=new();
    usb20_service_types::periodic_ep ep;
    ep.addr=5; ep.ep=2; ep.period=2; ep.phase=0;
    ep.read_dir=1; ep.iso=0; ep.cost_ticks=1600;
    s.command.p_schedule.push_back(ep);
    s.command.p_frames=8; s.command.p_ticks_per_slot=12000;
    s.command.p_addresses='{5}; s.command.p_endpoints='{1};
    s.command.p_reads='{0}; s.command.p_sizes='{64};
    s.command.p_lengths='{128}; s.command.p_zlps='{1};
    s.command.p_retries=2;
    repeat(128) s.command.p_bytes.push_back(32'h55);
    s.start(agent.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.

## Hub and direct calendar

See [Schedule hub splits and direct USB transfers on a shared microframe clock](hub_calendar.md). Runtime qualification remains NOT_RUN.

## High bandwidth ISO

See [Handle high bandwidth isochronous microframes on USB host and responder](iso_groups.md). Runtime qualification remains NOT_RUN.

## High bandwidth interrupt

See [Schedule high bandwidth USB interrupt traffic with persistent data toggles](interrupt_slots.md). Runtime qualification remains NOT_RUN.
