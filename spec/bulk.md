# USB 2.0 bulk transfers

Use one active host per link. This API targets direct full-speed and high-speed bulk endpoints. Split transactions continue to use the separate hub scheduling API. The reference clock represents one bit time at the selected speed. Connect resolved DP and DM with the appropriate idle state. The receiver samples on the reference rising edge and the sender changes symbols on falling edges.

## Host

Start usb20_bulk_transfer_seq on the active host sequencer. Each command owns the link for the transfer. The direct equivalent is usb20_if.bulk_transfer.

| Command field | Meaning |
|---|---|
| p_addr, p_ep, p_rd | Device address, nonzero endpoint number and direction (1 for IN) |
| p_mps | 8, 16, 32 or 64 bytes at full speed, 512 at high speed |
| p_data | One byte per 32-bit entry, low byte only. OUT input or IN result |
| p_requested | IN capacity. Zero requests a zero-length packet |
| p_append_zlp | Send an additional zero-length OUT packet after a nonempty multiple of p_mps. Empty OUT always sends one ZLP |
| p_retries, p_backoff_ticks | Additional attempts per packet and reference ticks between retries. Failed PINGs consume the same budget |
| p_completed, p_packets | Delivered byte count and accepted packet count, including accepted ZLPs |
| p_next_toggle | DATA selector for the next transaction on this pipe |
| p_history | One entry per attempt. Bits 31 through 24 hold the token PID, low bits the reply PID or zero on failed reception |

Check command.completion first. After normal task return, p_status is 0 for success, 1 for invalid input, 2 for STALL, 3 for exhausted retries and 5 for receive overflow. A short IN packet terminates the transfer. When an otherwise valid packet exceeds remaining capacity, the host acknowledges it, keeps the bytes that fit and reports overflow. The queue is copied out when the task returns. Driver cancellation or reset can prevent copy-out. Size cfg.max_cycles for the complete request, retries and backoff. capture_timeout controls individual response waits.

The host remembers DATA state by address, endpoint and direction. Duplicate IN packets are ACKed without delivering their bytes again. A high-speed OUT NYET commits the packet and requires PING before the next payload. NAK leaves the same payload pending. A successfully completed CLEAR_FEATURE resets the selected pipe. SET_CONFIGURATION resets all pipes for that address. Reset and explicit host bus reset clear the host table. If switching from raw transactions, synchronize the bus and monitor state before starting managed transfers.

## Device

Use peer.post_bulk_in(ep,mps,bytes,append_zlp) to enqueue a segmented transfer. The optional last argument defaults to zero. IN data stays queued until ACK. Configure bus.out_capacity[ep] in packets to enable bounded OUT buffering. Zero preserves the observation-only sink. Call peer.take_out(ep,packet_handle) to remove one packet. A full queue NAKs further data and PING. The packet filling the last slot receives NYET at high speed. Duplicate OUT requests receive ACK without a second queue entry. The optional ping_busy bit can hold off admission. Set flush_on_reset for automatic queue cleanup.

The usb20_endpoint_halt_seq command takes p_addr, p_ep, p_rd and p_set_halt. The usb20_endpoint_status_seq command reads p_halted through GET_STATUS. Check p_ok on both. Endpoint feature updates commit on the successful status handshake. The legacy stalled mask remains an independent injection override.

## Passive observation

Set bulk_in_mask and bulk_out_mask on usb20_cfg to indicate bulk endpoint numbers. Both masks default to zero. Use monitor.bulk_events for usb20_bulk_event objects. The event records the token, optional data PID, reply PID, bytes, acceptance, duplicate classification, malformed state and time interval. Only accepted nonduplicate data advances the observed toggle. The ordinary transfers port still reports individual packets. A fresh monitor assumes DATA0. The decoder follows successful endpoint clear and configuration writes on EP0. reset_pipe clears one entry after out-of-band synchronization. decode_limit bounds an incomplete exchange while the phase runs. Split-token traffic is excluded.

## Full-speed example

This example assumes address 5 has already been assigned and IN endpoint 2 is configured for 64 bytes. The short second packet terminates the request.

~~~systemverilog
task automatic transfer_example(input usb20_vip_pkg::usb20_agent host,
                                input usb20_vip_pkg::usb20_responder peer);
  usb20_vip_pkg::usb20_bulk_transfer_seq s=new();
  logic [31:0] bytes[$];
  for(int i=0;i<96;i++) bytes.push_back(i);
  if(!peer.post_bulk_in(2,64,bytes)) $fatal(1,"IN queue rejected the transfer");
  s.command.p_rd=1;
  s.command.p_addr=5;
  s.command.p_ep=2;
  s.command.p_mps=64;
  s.command.p_requested=128;
  s.command.p_retries=3;
  s.command.p_backoff_ticks=32;
  s.start(host.sequencer);
  $display("completion=%s received=%0d",s.command.completion.name(),s.command.p_completed);
endtask
~~~

See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), chapters 8 and 9. Static compilation only. Runtime qualification is deferred.

## Alternate settings

See [interface selection](interfaces.md) for GET_INTERFACE, SET_INTERFACE and descriptor-based endpoint routing.

## Endpoint queue limits and retries

See [token recovery and bounded IN admission](token_recovery.md) for missing handshakes, duplicate data and endpoint counters.

## Bulk scheduling

See [Schedule direct USB bulk pipes round robin with independent retries](bulk_round_robin.md). Runtime qualification remains NOT_RUN.

## Mixed periodic and bulk traffic

See [Schedule direct periodic and bulk USB traffic in one host calendar](mixed_calendar.md). Runtime qualification remains NOT_RUN.

## Full-speed suspend and resume

See [Support host initiated full speed USB suspend and resume](fs_suspend_resume.md). Runtime qualification remains NOT_RUN.
