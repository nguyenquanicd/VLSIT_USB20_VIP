# USB 2.0 Link Power Management

## BOS capability advertisement and discovery

Set the advertised Device descriptor's `bcdUSB` to 0201h or newer and call `configure_lpm_bos()` before `usb20_responder_if.serve()`. This installs a BOS descriptor with one USB 2.0 Extension capability and sets `bmAttributes[1]` for LPM. Pass a different bitmap when needed, retaining bit 1. For a BOS with multiple capability descriptors, call `install_bos_descriptor(bytes)` with the complete set. The current speed's Device descriptor controls BOS availability on a dual-speed responder. GET_DESCRIPTOR uses type 0Fh, index zero and a device-recipient IN request, and returns up to the host's requested length.

On the host, start `usb20_discover_lpm_seq` with the assigned device address and current EP0 maximum packet size, or call `discover_lpm_capability` directly. The service reads the Device prefix first. USB versions earlier than 0201h return success with `bos_available=0` and no BOS request. Otherwise the host fetches the five-byte BOS header and the full descriptor set. It checks the header, total length, descriptor count, capability boundaries and USB 2.0 Extension length and uniqueness. Other well-formed capability types are retained in the raw BOS queue.

On success, inspect `p_capability.bcd_usb`, `bos_available`, `usb20_extension`, `usb20_attributes` and `lpm`. An installed BOS without USB 2.0 Extension, or an Extension with bit 1 clear, reports `lpm=0`. Status 1 means invalid input, 2 means a failed control transfer, and 3 means an inconsistent or malformed descriptor. The raw BOS output is populated only after the complete set is accepted. Use a separate LPM request to exercise the reported capability.

[USB 2.0 Link Power Management ECN, section 3](https://kyb.fei.tuke.sk/PSvR/Literatura/USB2.pdf#page=9)

## Host request service

Use `usb20_lpm_request_seq` on the normal sequencer, or call `usb20_if.host_lpm_request` while the caller exclusively owns the full-speed or high-speed link. Select the speed before the service. Supply the target address and endpoint. The UVM command defaults to endpoint zero, link state L1, HIRD zero and remote wake disabled. To change the requested state or wake policy, set the corresponding members of `p_attributes`. Keep its reserved bits zero.

The service emits the EXT token with address and endpoint, waits the host inter-packet interval, then emits a distinct LPM subpacket with its own CRC5. The start-of-response wait defaults to 17 full-speed or 776 high-speed reference ticks at one tick per bit. Set `p_response_ticks` to override the start window. A separate bounded receive interval allows a handshake that starts at the end of the window to finish.

| Status | Meaning |
| --- | --- |
| 0 | Valid handshake. `p_response_pid` is ACK (2), NYET (6), or STALL (14). |
| 1 | Invalid arguments or unavailable transmit state. |
| 2 | Malformed or unexpected response. |
| 3 | No complete handshake within the receive budget. |
| 4 | Direct call interrupted by reset. |

When using UVM, inspect the inherited `completion` field first for driver reset or watchdog cancellation. The service issues one request. Schedule any retry or resume according to the observed handshake. Use BOS capability discovery before sending LPM to an enumerated device. Responder L1 behavior is tracked separately.

[USB 2.0 base specification, sections 7.1.18–7.1.19](https://www.alsa-project.org/files/pub/manuals/usb/usb_20.pdf#page=196)

## Passive transaction decode

Set `usb20_cfg.monitor_lpm=1` on a full-speed or high-speed monitor. Set `monitor_hs` to match the link. Subscribe to `agent.monitor.lpm_events` to receive `usb20_lpm_event` observations. The decoder checks the 24-bit EXT token and the following 24-bit extended token independently, including PID complement and CRC5. It uses the EXT packet's address and endpoint, and the LPM subpacket's `link_state`, `hird`, `remote_wake` and reserved bits.

The packet stream retains both tokens. `extended_token` identifies the second packet. Its `frame_number` field holds the raw 11 attribute bits. The monitor interprets the LPM subPID in the context of a valid EXT token because the same PID bits identify DATA0 in an ordinary packet.

A single event reports the request and its ACK, NYET or STALL handshake. Check `has_attributes` and `has_response` before using the respective fields. The monitor also publishes an incomplete event when an unrelated packet interrupts the exchange, the observation window expires, or reset aborts it. An orphan or damaged EXT prefix remains visible in the packet stream. Configure `lpm_gap_ticks` to bound the wait from the end of each token to the start of the next packet. Zero selects the monitor's default windows of 17 full-speed or 776 high-speed reference ticks with one reference sample per bit. Ordinary per-packet `decode_limit` still applies during packet decoding.

An observed ACK records the accepted request. Link-state transition timing, resume and remote wake need separate observation. Responder L1 behavior remains open. Runtime qualification remains NOT_RUN.

[USB 2.0 Link Power Management ECN, sections 2.1–2.2](https://kyb.fei.tuke.sk/PSvR/Literatura/USB2.pdf#page=7)
