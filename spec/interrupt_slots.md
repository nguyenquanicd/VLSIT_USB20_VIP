# High bandwidth interrupt endpoints

Use configure_interrupt on host and responder link before traffic. Match the active device address, endpoint direction, maximum packet bytes and transaction count to the selected high-speed endpoint descriptor. Use a non-ISO periodic descriptor in run_periodic, mixed_calendar or hub_calendar. Configure the responder endpoint to accept that direction. Both zero geometry values remove the override.

The host attempts up to the configured transaction count in each eligible microframe, subject to remaining time. The cost_ticks field can increase the per-attempt reservation. NAK or STALL ends the endpoint visit. A timeout or duplicate IN consumes one opportunity and can be retried with the retained DATA0/DATA1 state. Valid duplicate IN packets are acknowledged without delivery. After STALL the scheduler skips the descriptor while its response is 14. After a successful CLEAR_FEATURE(ENDPOINT_HALT), clear response and reset toggle to DATA0 to resume. If resetting or reconfiguring a pipe, initialize its descriptor before scheduling it again.

On IN, the descriptor accumulates accepted bytes in bytes and stops the visit at a short packet. Drain the accumulated results between calls as needed. Post one responder packet per IN transaction. On OUT, bytes is a pending byte queue and an ACK consumes one packet from its head. An empty OUT queue is idle. An OUT zero-length packet can still be sent through the ordinary transaction API. The responder rejects oversized OUT data and uses NAK for a full buffer. Configured interrupt OUT does not use PING or NYET.

Response holds the last attempt outcome for an endpoint visit. Zero indicates no valid response, no packet requested or an invalid payload. Missed counts insufficient slot budget or a failed final attempt. Use the host calendar watchdog and peer timing settings to bound stalls. The reference is [USB 2.0 section 5.9.1](https://sinelab.net/pdf/usb-20-specification.pdf#page=84).

~~~systemverilog
  import usb20_vip_pkg::*;
  task automatic example(virtual usb20_if host,virtual usb20_responder_if peer,usb20_agent agent);
    usb20_run_periodic_seq seq=new();
    usb20_service_types::periodic_ep ep;
    if(!host.configure_interrupt(5,3,0,1024,3)) return;
    if(!peer.link.configure_interrupt(5,3,0,1024,3)) return;
    ep.addr=5; ep.ep=3; ep.period=1; ep.phase=0; ep.read_dir=0; ep.iso=0;
    repeat(2200) ep.bytes.push_back(32'h5a);
    seq.command.p_schedule.push_back(ep);
    seq.command.p_frames=2;
    seq.command.p_ticks_per_slot=60000;
    seq.start(agent.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.
