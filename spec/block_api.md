# USB 2.0 block API

Full-speed DATA0/1/2 and MDATA with CRC16, zero-length payloads, SOF, token and handshake PIDs, digital reset, full-speed packet receive with NRZI decoding, bit unstuffing, PID complement and CRC checks. Reference profile — USB 2.0 Chapter 8.

Create a usb20_seq and assign transaction = usb20_item::type_id::create("request") on that sequence. Set transaction.extended_mode to 1. Fill transaction.words and optional masks using push_back before starting on the active sequencer. Each entry is a 32-bit four-state value. Set the scalar options explicitly as needed. These options are independent of the original single-request fields.

One payload byte per entry for data PIDs. Token and SOF use scalar fields. PID is the low nibble. Set reset_bits for a standalone SE0 interval in bit periods. Supply a full-speed bit clock and schedule interpacket delays externally.

| Transaction field | Initial value |
|---|---|
| opt_pid | 3 |
| opt_addr | 0 |
| opt_ep | 0 |
| opt_frame_number | 0 |
| opt_reset_bits | 0 |

Status 0 indicates task completion, 1 rejects an invalid option or length, 2 reports a bus or frame error, 3 reports busy or arbitration loss, and 4 reports reset or watchdog expiry. Inspect responses and words after the sequence finishes. A partial result following reset is invalid. Increase cfg.max_cycles for long transfers.

The initial single-role scope is extended below. This is an unqualified source extension. Pin samples are available through monitor.samples. They do not constitute a protocol decoder or compliance evidence.


## Frame capture

Set transaction.capture to 1. It takes priority over extended_mode. Start in J idle. Sample the resolved input pair once per bit at the bit center. Responses return the PID nibble. Words hold payload bytes or one 11-bit token field. A separate peer must generate any handshake.


## Updated scope

Full-speed endpoints, descriptor and control transfers, SOF scheduling and chirp stimulus. Use host_packet with PID 5 and an externally scheduled frame number. host_transaction handles one IN, OUT or SETUP transaction. control_request packs setup bytes in wire order starting at the low byte. Issue GET_DESCRIPTOR, SET_ADDRESS and SET_CONFIGURATION through this API. Bound response time externally.

The scheduler owns the link. Reserve enough bandwidth and use the correct HS bit tick. Oversubscribed endpoints report missed reservations. See [USB 2.0 split transactions](https://www.usb.org/document-library/usb-20-specification). See [responder usage](responder.md).


## Extended profile

[HS packet timing, chirp detection, device enumeration and periodic endpoint scheduler](extensions.md). The extended profile documents optional modes beyond the baseline above. Verification is deferred.


## HS SPLIT tokens, control and bulk phases, HID and CDC helpers

See the [profile API and configuration](profiles.md). Runtime qualification is deferred.


## Periodic interrupt and isochronous hub splits

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## SOF scheduling with multiple periodic hub routes

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## HID and CDC control responses plus high-speed hub translation

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.


## Downstream USB ports

See [transaction translator wiring and completion handling](downstream.md).

## Alternate settings

See [interface selection](interfaces.md) for GET_INTERFACE, SET_INTERFACE and descriptor-based endpoint routing.
