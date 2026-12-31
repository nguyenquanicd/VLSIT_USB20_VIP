# Round-robin bulk transfers

Run usb20_bulk_round_robin_seq under one active host grant or call bulk_round_robin directly. Each round visits all pending direct [bulk pipes](bulk.md) in input order. Each visit attempts at most one data packet, optionally preceded by a high-speed PING. A failed PING consumes the visit. This service owns the link and does not interleave hub splits or periodic traffic.

Specify equal-length addresses, endpoints, reads, sizes (maximum packet bytes), lengths and zlps queues. Use each address, nonzero endpoint and direction combination at most once. Use speed-appropriate sizes and register the active interfaces before submission when applicable. All pipes share the bus speed.

Concatenate exactly lengths[i] entries per pipe in bytes, one unsigned octet per 32-bit word for OUT or placeholders for IN. An IN short packet leaves unused entries unchanged. A zero length still requests one packet. Set zlps only for OUT to append a terminating zero-length packet after a nonempty multiple of the packet size.

* retries is the number of additional visits per packet. The counter resets on acceptance. If any retry is due, backoff_ticks is applied once at the end of that round. Toggle and PING state are shared with bulk_transfer.
* completed, packets, codes and toggles are indexed by pipe. A terminal failure removes only that pipe. status returns the first terminal error in execution order. Codes follow bulk_transfer. A packet larger than the endpoint maximum is logged and left unacknowledged. An accepted packet exceeding the remaining buffer retains the bytes that fit and reports overflow.
* owners[k] identifies the pipe for history[k], using the token and response PID encoding from bulk_transfer. Preflight rejects layouts whose worst-case token log exceeds 2147483647 entries. Size the driver watchdog for every pipe and retry. Discard results on driver abort.

This full-speed example sends two OUT packets plus a ZLP and requests up to three IN packets from another endpoint.

~~~systemverilog
  import usb20_vip_pkg::*;
  task automatic example(usb20_agent agent);
    usb20_bulk_round_robin_seq s=new();
    s.command.p_addresses='{5,5};
    s.command.p_endpoints='{1,2};
    s.command.p_reads='{0,1};
    s.command.p_sizes='{64,64};
    s.command.p_lengths='{128,192};
    s.command.p_zlps='{1,0};
    s.command.p_retries=4;
    s.command.p_backoff_ticks=8;
    repeat(128) s.command.p_bytes.push_back(32'h55);
    repeat(192) s.command.p_bytes.push_back(0);
    s.start(agent.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.

## Mixed periodic and bulk traffic

See [Schedule direct periodic and bulk USB traffic in one host calendar](mixed_calendar.md). Runtime qualification remains NOT_RUN.

## Hub and direct calendar

See [Schedule hub splits and direct USB transfers on a shared microframe clock](hub_calendar.md). Runtime qualification remains NOT_RUN.
