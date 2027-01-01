# USB 2.0 Link Power Management

## BOS capability advertisement and discovery

Set the advertised Device descriptor's `bcdUSB` to 0201h or newer and call `configure_lpm_bos()` before `usb20_responder_if.serve()`. This installs a BOS descriptor with one USB 2.0 Extension capability and sets `bmAttributes[1]` for LPM. Pass a different bitmap when needed, retaining bit 1. For a BOS with multiple capability descriptors, call `install_bos_descriptor(bytes)` with the complete set. The current speed's Device descriptor controls BOS availability on a dual-speed responder. GET_DESCRIPTOR uses type 0Fh, index zero and a device-recipient IN request, and returns up to the host's requested length.

On the host, start `usb20_discover_lpm_seq` with the assigned device address and current EP0 maximum packet size, or call `discover_lpm_capability` directly. The service reads the Device prefix first. USB versions earlier than 0201h return success with `bos_available=0` and no BOS request. Otherwise the host fetches the five-byte BOS header and the full descriptor set. It checks the header, total length, descriptor count, capability boundaries and USB 2.0 Extension length and uniqueness. Other well-formed capability types are retained in the raw BOS queue.

On success, inspect `p_capability.bcd_usb`, `bos_available`, `usb20_extension`, `usb20_attributes` and `lpm`. An installed BOS without USB 2.0 Extension, or an Extension with bit 1 clear, reports `lpm=0`. Status 1 means invalid input, 2 means a failed control transfer, and 3 means an inconsistent or malformed descriptor. The raw BOS output is populated only after the complete set is accepted. Use a separate LPM request to exercise the reported capability.

[USB 2.0 Link Power Management ECN, section 3](https://kyb.fei.tuke.sk/PSvR/Literatura/USB2.pdf#page=9)

## BESL capability and resume timing

Call `configure_besl_bos(baseline, deep)` on the responder to advertise BESL support in the USB 2.0 Extension descriptor. Use codes 0–15 for recommended operating points and −1 to omit a recommendation. For example, `configure_besl_bos(4,7)` advertises a 400 µs baseline and a 2 ms deep recommendation. The same Device descriptor version requirement applies as for ordinary BOS. Installing a BOS with BESL enabled also selects the alternate HIRD timing for the device responder.

Host BOS discovery returns `besl`, `baseline_besl_valid`, `baseline_besl`, `deep_besl_valid` and `deep_besl` in `p_capability`. Set `p_besl_mode=1` on `usb20_lpm_request_seq` after selecting this profile for the link. Set `p_attributes.hird` to the BESL code to send in bits 7:4. This field name remains the same for both profiles.

With BESL active, host-directed resume drives K for the corresponding alternate HIRD duration from Table X-X1. For example, code 4 drives K for 350 µs and targets transaction service 400 µs after resume starts. Reflected remote wake retains its dedicated K-duration setting. Both paths wait for end-of-resume recovery and the selected service time before the host service returns. Device-side `lpm_resume_service_at` reports that nominal point without delaying acceptance of otherwise valid traffic after recovery.

For a downstream hub port, call `configure_port_lpm_besl(port)` before serving hub requests. Use the same four-bit code on Set-and-Test entry and Clear Port Feature (PORT_L1). The hub handles alternate HIRD and reflected wake on that port. It reports exit completion through the change bit and holds traffic until the BESL service point. A traffic scheduler using these services owns when to issue the first periodic or asynchronous transaction after resume.

[USB 2.0 LPM errata, USB 2.0 Extension capability and BESL/HIRD encodings](https://git.nefarius.at/nefarius/USB-Bluetooth-Specs/media/commit/44dc511c13f5feba7fb91625e8acb1775f3ddefe/usb_20_0702115/USB2-LPM-Errata-final.pdf#page=5)

## Host request service

Use `usb20_lpm_request_seq` on the normal sequencer, or call `usb20_if.host_lpm_request` while the caller exclusively owns the full-speed or high-speed link. Select the speed before the service. Supply the target address and use endpoint zero. The UVM command defaults to endpoint zero, link state L1, HIRD zero and remote wake disabled. To change the requested state or wake policy, set the corresponding members of `p_attributes`. Keep its reserved bits zero.

The service emits the EXT token with address and endpoint, waits the host inter-packet interval, then emits a distinct LPM subpacket with its own CRC5. The start-of-response wait defaults to 17 Low-/Full-Speed or 776 High-Speed reference ticks at one tick per bit. Set `p_response_ticks` to override the start window. A separate bounded receive interval allows a handshake that starts at the end of the window to finish.

| Status | Meaning |
| --- | --- |
| 0 | Valid handshake. `p_response_pid` is ACK (2), NYET (6), or STALL (14). |
| 1 | Invalid arguments or unavailable transmit state. |
| 2 | Malformed or unexpected response. |
| 3 | No complete handshake within the receive budget. |
| 4 | Direct call interrupted by reset. |

When using UVM, inspect the inherited `completion` field first for driver reset or watchdog cancellation. The sequence defaults to at most three attempts. Set `p_max_attempts` to one for a single request. The direct call defaults to one attempt and accepts an optional `max_attempts` from one through three. It retries a malformed, unexpected or missing handshake only if the bus is idle and the next EXT can start before the retry window expires from the end of the previous LPM token. The model uses eight microseconds at Full-Speed and High-Speed, and the Low-Speed window described below. A valid ACK, NYET or STALL ends the request without retry. Use BOS capability discovery before sending LPM to an enumerated device.

[USB 2.0 base specification, sections 7.1.18–7.1.19](https://www.alsa-project.org/files/pub/manuals/usb/usb_20.pdf#page=196)

## Direct-link host L1 resume

An ACK to an L1 request sets `host_lpm_in_l1` and latches HIRD and remote-wake permission on the host interface. On a high-speed link, wire the host's `hs_full_speed_term` into the resolved-bus termination model. Keep data and SOF traffic quiescent until resume completes.

Use `usb20_lpm_resume_seq` or `host_lpm_resume`. With `p_wait_time=0`, the host waits until 60 µs from ACK to allow L1 entry and the minimum residency, then drives K for `50 µs + 75 µs × HIRD`. With a nonzero `p_wait_time`, arm the sequence while the line is idle J and before the device starts remote wake. The service requires permission from the accepted LPM request. It qualifies K for 2.5 µs, then reflects it for `p_reflect_time` (60 µs by default, through 990 µs).

Full-speed exit drives SE0 for two low-speed bit times followed by J. High-speed exit removes full-speed termination during SE0 and restores high-speed idle without a J tail. Both paths wait ten microseconds of recovery before releasing the host service. Resume status is 0 on completion, 1 for an invalid request or unavailable L1 state, 2 for unexpected signaling, 3 when the remote wake wait expires, and 4 on reset. A wait timeout retains the L1 state so the host can rearm or initiate resume.

[USB 2.0 Link Power Management ECN, sections 4.1–4.2](https://kyb.fei.tuke.sk/PSvR/Literatura/USB2.pdf#page=12) · [HIRD encoding table](https://docs.amd.com/r/en-US/ug1087-zynq-ultrascale-registers/PORTPMSC_20-USB3_XHCI-Register)

## Direct-device L1 responder

Set `lpm_enable=1` on a direct full-speed or high-speed `usb20_responder_if` before `serve()`. Configure BOS separately for an enumerated device that advertises the feature. The responder checks both token CRC5 fields and the EXT address. It sends ACK to accept L1, NYET when `lpm_busy` is set, or STALL for an unsupported link state. Unsupported or damaged extensions elicit no handshake. During the post-ACK retry window the responder can acknowledge the same LPM request again.

The responder starts L1 entry after a nominal 9 µs delay from ACK. While `lpm_asleep` is set it suppresses normal traffic and retains the current address, configuration and data toggles. For a high-speed link, wire `hs_full_speed_term` into the resolved bus termination model. L1 uses full-speed idle J and K signaling at both speeds. After the minimum 50 µs L1 residency, a qualified K followed by the speed-appropriate end of resume starts a 10 µs recovery interval. At full speed the end is two low-speed bit times of SE0 followed by J. At high speed it is the transition to high-speed idle SE0.

To generate a device wake, call `lpm_request_remote_wakeup(status)` after the residency interval. The accepted LPM request must have set `bRemoteWake`. The responder drives K for 50 µs and releases the bus for the host's continuation of resume. A K pulse alone leaves the responder in L1. Inspect `lpm_entries`, `lpm_resumes` and `lpm_wake_signals` for counts since reset. Wake status is 0 when the pulse finishes, 2 when the link or authorization is ineligible, and 4 when reset interrupts the request.

[USB 2.0 Link Power Management ECN, sections 4.1–4.2 and Table 4-6](https://kyb.fei.tuke.sk/PSvR/Literatura/USB2.pdf#page=23)

## Hub downstream PORT_L1

Enable `hub_lpm_enable` on a hub responder with connected Low-Speed, Full-Speed or High-Speed port workers. Configure and address the hub before issuing a port command. For a High-Speed downstream port, supply the hub's High-Speed reference clock and use `hub.port_l1_full_speed_term[port]` in the resolved termination model. The controls use the original HIRD profile by default and accept the alternate timing on BESL-enabled ports.

| UVM action in `usb20_hub_lpm_seq` | Hub request |
| --- | --- |
| `HUB_LPM_ENTER` | `SetAndTestPortFeature(PORT_L1)`, request 12 and feature 10 |
| `HUB_LPM_RESUME` | `ClearPortFeature(PORT_L1)`, feature 10 |
| `HUB_LPM_ACK_CHANGE` | `ClearPortFeature(C_PORT_L1)`, feature 23 |

Supply `p_hub_addr`, `p_port` (1–15) and the hub's EP0 maximum packet size. Enter also uses `p_device_addr`, `p_hird` and `p_remote_wake`. Use the same HIRD on entry and host-driven resume. The equivalent direct API is `usb20_if.hub_lpm_port`.

The hub stops forwarding to the selected port while it requests L1. EP0 NAKs data-stage INs until the worker finishes. The host service retries those INs up to `p_nak_retries` (default 32) without repeating SETUP. On a successful control transfer, the entry completion byte is 00h for ACK or a port already in L1, 10h for NYET, 11h for timeout or an ineligible port, and 30h for STALL. Other ports continue independently.

Port GET_STATUS exposes L1 at bit 5 of `wPortStatus`. An accepted downstream wake or host-issued clear resumes the selected port. Completion clears its L1 status, sets bit 5 of `wPortChange` and signals the hub status endpoint. The change latch is cleared by `HUB_LPM_ACK_CHANGE`. Hub upstream L1 and multi-hop wake use the configuration below.

[USB 2.0 Link Power Management ECN, section 4.10](https://kyb.fei.tuke.sk/PSvR/Literatura/USB2.pdf#page=24) · [USB 2.0 LPM errata, Set-and-Test request and completion codes](https://git.nefarius.at/nefarius/USB-Bluetooth-Specs/media/commit/44dc511c13f5feba7fb91625e8acb1775f3ddefe/usb_20_0702115/USB2-LPM-Errata-final.pdf#page=6)

## Upstream hub L1 and cascaded wake

Enable both `lpm_enable` and `hub_lpm_enable` on each hub that accepts LPM on its upstream face. Advertise its upstream capability through BOS and use the existing High-Speed full-speed termination indication when appropriate. The upstream-facing hub can accept L1 when each powered, enabled downstream link is already in L1 or L2 and there is no active port transition or TT wire operation. An enabled link still in L0 causes NYET. Enter the downstream links first when configuring a chain.

The hub stops forwarding normal traffic across an upstream L1 link. When a qualified, wake-authorized downstream L1 port signals K, the hub reflects K only on that port. If its upstream link is also in L1 and has remote wake permission, it concurrently requests wake upstream. A parent hub may repeat the same operation, with the root host listening through `usb20_lpm_resume_seq`. The originating downstream port holds K until the hub observes a valid upstream end of resume. It then generates end of resume for the downstream link's speed, applies recovery and BESL if configured, and reports `C_PORT_L1` for the origin. Adjacent ports keep their existing power states.

If upstream remote wake permission is clear, the requesting downstream port can complete its local resume and retain the status change for the next upstream poll. If the hub does request upstream wake but receives no valid end of resume in 944 µs, it releases downstream K and keeps that port in L1. Host-initiated upstream resume restores the upstream link. Software can subsequently clear PORT_L1 on individual downstream links.

The LPM token's endpoint field is required to be zero. The responder ignores a nonzero endpoint on an EXT/LPM request, and the passive packet monitor marks that EXT token malformed.

[USB 2.0 Link Power Management ECN, Figure 4-4 and Table 4-1](https://kyb.fei.tuke.sk/PSvR/Literatura/USB2.pdf#page=13) · [USB 2.0 LPM errata, wake and upstream timing](https://git.nefarius.at/nefarius/USB-Bluetooth-Specs/media/commit/44dc511c13f5feba7fb91625e8acb1775f3ddefe/usb_20_0702115/USB2-LPM-Errata-final.pdf#page=7)

## Low-Speed LPM

For a direct Low-Speed bench, clock `usb20_if` and `usb20_responder_if` at the Low-Speed bit rate and set `lpm_low_speed=1` on both endpoints. The packet engines use normalized polarity: connect the internal DP signal to physical D− and internal DM to physical D+ in both directions. The `usb20_tt_port` wiring performs this normalization for a Low-Speed downstream device. Leave the ordinary direct-link LPM enable and BOS configuration in place.

A Low-Speed host still waits in bit times for the handshake. It allows an error retry to begin within a 16 µs model window from the end of the previous LPM subpacket, including the response timeout and turnaround. The Low-Speed responder admits a retry whose EXT starts in its bounded replay window and whose endpoint and LPM attributes match the request it acknowledged. It can re-ACK that retry during nominal L1 entry and restart minimum-residency timing. Normal traffic remains gated in L1. Resume drives normalized K and uses the Low-Speed SE0/J end-of-resume waveform on the physical link.

On a Low-Speed hub port, issue the same Set-and-Test or Clear request to the hub. The port worker uses the Low-Speed clock and normalized polarity for the downstream LPM exchange. The hub's EP0 remains at the hub's own speed.

Set `monitor_low_speed=1` for Low-Speed packet and LPM events. If the passive input pins carry physical rather than normalized polarity, also set `monitor_swap_ls_input=1`. Locally driven outputs of the normalized interface and raw pin samples retain their original ordering.

[USB 2.0 LPM errata, Low-Speed retry timing](https://git.nefarius.at/nefarius/USB-Bluetooth-Specs/media/commit/44dc511c13f5feba7fb91625e8acb1775f3ddefe/usb_20_0702115/USB2-LPM-Errata-final.pdf#page=7)

## Passive transaction decode

Set `usb20_cfg.monitor_lpm=1` and configure the monitor's speed with `monitor_hs` or `monitor_low_speed`. Subscribe to `agent.monitor.lpm_events` to receive `usb20_lpm_event` observations. The decoder checks the 24-bit EXT token and the following 24-bit extended token independently, including PID complement and CRC5. It uses the EXT packet's address and endpoint, and the LPM subpacket's `link_state`, `hird`, `remote_wake` and reserved bits.

The packet stream retains both tokens. `extended_token` identifies the second packet. Its `frame_number` field holds the raw 11 attribute bits. The monitor interprets the LPM subPID in the context of a valid EXT token because the same PID bits identify DATA0 in an ordinary packet.

A single event reports the request and its ACK, NYET or STALL handshake. Check `has_attributes` and `has_response` before using the respective fields. The monitor also publishes an incomplete event when an unrelated packet interrupts the exchange, the observation window expires, or reset aborts it. An orphan or damaged EXT prefix remains visible in the packet stream. Configure `lpm_gap_ticks` to bound the wait from the end of each token to the start of the next packet. Zero selects the monitor's default windows of 17 full-speed or 776 high-speed reference ticks with one reference sample per bit. Ordinary per-packet `decode_limit` still applies during packet decoding.

An observed ACK records the accepted request. Link-state transition timing, resume and remote wake need separate observation. Runtime qualification remains NOT_RUN.

[USB 2.0 Link Power Management ECN, sections 2.1–2.2](https://kyb.fei.tuke.sk/PSvR/Literatura/USB2.pdf#page=7)
