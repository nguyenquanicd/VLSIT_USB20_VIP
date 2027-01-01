# Shared high-speed host calendar

Call hub_calendar on usb20_if or use usb20_hub_calendar_seq. Set high_speed and supply the host bit clock. Supply one or more [periodic split reservations](split_planning.md) and any number of direct periodic descriptors and [bulk pipes](mixed_calendar.md), including zero. Use a unique address, endpoint and direction for each entry across the lists. All endpoints must be nonzero. The example combines an interrupt IN behind the hub with a direct interrupt IN and bulk OUT.

Frames counts full frames (1 through 65536). Each frame occupies eight microframes of ticks_per_slot ticks. Set first_frame to the absolute starting frame. Use plan_splits with the same window to choose movable phases beforehand. Placement in hub_calendar is strict. Every due split chain must fit or execution returns before driving. Split periods use frames. Direct periods use absolute microframes starting at eight times first_frame.

Each microframe emits one SOF. A reserved split step goes first. With share_slots clear all reserved slots, including gap and unused completion slots, exclude direct traffic. With share_slots set, due direct interrupt and single-transaction ISO endpoints may use residual time after the split step. Direct bulk then uses round robin with the remaining budget. Direct periodic misses increment missed. One active split chain at a time owns the fragment buffer.

Inspect split result, missed, toggle and payload independently of bulk status. Direct bulk slots_used indexes microframes relative to the start. Status 1 indicates invalid inputs, 100 indicates unfinished bulk work and 101 indicates a split placement conflict. Other bulk codes follow mixed_calendar. An overrun takes precedence and returns 102, drops output enable and marks pending bulk pipes with 102. overrun_slot gives the zero-based interrupted microframe or all ones otherwise. Discard the interrupted transaction and resynchronize the link before reuse. Set the driver watchdog above the full calendar duration.

~~~systemverilog
  import usb20_vip_pkg::*;
  task automatic example(usb20_agent agent);
    usb20_hub_calendar_seq s=new();
    usb20_service_types::periodic_ep ep;
    usb20_service_types::reservation_t route;
    route.hub=2; route.port_no=1; route.addr=4; route.ep=1;
    route.rd=1; route.period=1; route.phase=0; route.attempts=3;
    s.command.p_entries.push_back(route);
    s.command.p_share_slots=1; s.command.p_first_frame=10;
    ep.addr=5; ep.ep=2; ep.period=2; ep.phase=0;
    ep.read_dir=1; ep.iso=0; ep.cost_ticks=1600;
    s.command.p_schedule.push_back(ep);
    s.command.p_frames=2; s.command.p_ticks_per_slot=60000;
    s.command.p_addresses='{5}; s.command.p_endpoints='{1};
    s.command.p_reads='{0}; s.command.p_sizes='{512};
    s.command.p_lengths='{128}; s.command.p_zlps='{1};
    s.command.p_retries=2;
    repeat(128) s.command.p_bytes.push_back(32'h55);
    s.start(agent.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.

## High bandwidth ISO

See [Handle high bandwidth isochronous microframes on USB host and responder](iso_groups.md). Runtime qualification remains NOT_RUN.

## Hub port wake and status interrupt

See [Report USB hub port wake on the status interrupt endpoint](hub_status_interrupt.md). Runtime qualification remains NOT_RUN.

## Transaction translator recovery

See [Implement USB hub transaction translator recovery](hub_tt_recovery.md). Runtime qualification remains NOT_RUN.

## Host TT control and recovery

See [Host control and recovery of USB 2.0 transaction translators](host_tt_control.md). Runtime qualification remains NOT_RUN.
