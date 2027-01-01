# USB 2.0 Link Power Management

## Passive transaction decode

Set `usb20_cfg.monitor_lpm=1` on a full-speed or high-speed monitor. Set `monitor_hs` to match the link. Subscribe to `agent.monitor.lpm_events` to receive `usb20_lpm_event` observations. The decoder checks the 24-bit EXT token and the following 24-bit extended token independently, including PID complement and CRC5. It uses the EXT packet's address and endpoint, and the LPM subpacket's `link_state`, `hird`, `remote_wake` and reserved bits.

The packet stream retains both tokens. `extended_token` identifies the second packet. Its `frame_number` field holds the raw 11 attribute bits. The monitor interprets the LPM subPID in the context of a valid EXT token because the same PID bits identify DATA0 in an ordinary packet.

A single event reports the request and its ACK, NYET or STALL handshake. Check `has_attributes` and `has_response` before using the respective fields. The monitor also publishes an incomplete event when an unrelated packet interrupts the exchange, the observation window expires, or reset aborts it. An orphan or damaged EXT prefix remains visible in the packet stream. Configure `lpm_gap_ticks` to bound the wait from the end of each token to the start of the next packet. Zero selects the monitor's default windows of 18 full-speed or 736 high-speed reference ticks with one reference sample per bit. Ordinary per-packet `decode_limit` still applies during packet decoding.

An observed ACK records the accepted request. Link-state transition timing, resume and remote wake need separate observation. Host request generation, responder L1 behavior and BOS capability advertisement remain open. Runtime qualification remains NOT_RUN.

[USB 2.0 Link Power Management ECN, sections 2.1–2.2](https://kyb.fei.tuke.sk/PSvR/Literatura/USB2.pdf#page=7)
