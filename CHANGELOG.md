# Unreleased

Added USB full-speed and high-speed responder descriptor profiles and host discovery for Device Qualifier and Other-Speed Configurations.

Initial unverified initiator and pin monitor preview.

## Unreleased block API

Full-speed DATA0/1/2 and MDATA with CRC16, zero-length payloads, SOF, token and handshake PIDs, digital reset. Verification deferred.


## Responder extension

Full-speed endpoint responder with SETUP decoding, descriptor reads, deferred address assignment, configuration and endpoint queues. Digital high-speed chirp stimulus. [Integration and limitations](spec/responder.md). Verification deferred.


## Unreleased extended profile

HS packet timing, chirp detection, device enumeration and periodic endpoint scheduler. See [integration notes](spec/extensions.md).


## HS SPLIT tokens, control and bulk phases, HID and CDC helpers

See the [profile API and configuration](spec/profiles.md). Runtime qualification is deferred.


## Periodic interrupt and isochronous hub splits

See the [advanced mode API and configuration](spec/modes.md). Runtime qualification is deferred.


## SOF scheduling with multiple periodic hub routes

See the [combined mode API](spec/combinations.md). Runtime qualification is deferred.


## HID and CDC control responses plus high-speed hub translation

See the [peer and monitor API](spec/peer_modes.md). Runtime qualification is deferred.


## USB FS and HS packet boundaries

See the [decoded transfer API](spec/monitor.md). Clone any published transaction before retaining or modifying it. Runtime qualification is deferred.


## Constrained stimulus and functional coverage

See [sequence classes and monitor coverage](spec/stimulus.md). Runtime qualification remains deferred.


## Sequenced operations

See [multi-step UVM operations](spec/services.md) for command fields and an example.


## High-speed PING and packet CRC

The decoder checks CRC5 for token and SPLIT fields and CRC16 for data including zero-length packets. Use usb20_ping_seq on the high-speed host. Set command.p_addr, command.p_ep and retry_limit. Only NAK triggers a retry. history contains returned PIDs in attempt order. ACK is 2, NAK is 10 and STALL is 14. Check command.completion first. The device responder uses stalled and ping_busy per endpoint and ignores isochronous OUT PING. A PING leaves the DATA toggle unchanged.

Runtime qualification remains deferred.


## Endpoint-routed IN packets

Use peer.post with packet.id set to endpoint 1 through 15. The UVM wrapper now enqueues a copy in in_queue[id], the queue actually consumed on IN. Pre-segment transfers into endpoint-sized payloads. Endpoint zero uses the control engine. In direct mode continue to use bus.in_queue[ep].

See [response policy and reset behavior](spec/responder.md).


## Bulk transfers

See [host retries, endpoint queues and passive observation](spec/bulk.md).


## Downstream USB ports

See [transaction translator wiring and completion handling](spec/downstream.md).


## Streaming USB translator

[ISO fragment forwarding, late errors and downstream frame markers](spec/downstream.md#streaming-iso-out) are available on attached ports.

## Alternate settings

See [interface selection](spec/interfaces.md) for GET_INTERFACE, SET_INTERFACE and descriptor-based endpoint routing.

## Configuration discovery

See [enumeration](spec/enumeration.md) for descriptor inventory, deferred selection, switching by value and unconfiguration with readback.

## Split reservation planning

Use [plan_splits](spec/split_planning.md) to place fixed and movable routes before running split_calendar.

## Endpoint queue limits and retries

See [token recovery and bounded IN admission](spec/token_recovery.md) for missing handshakes, duplicate data and endpoint counters.

## Bulk scheduling

See [Schedule direct USB bulk pipes round robin with independent retries](spec/bulk_round_robin.md). Runtime qualification remains NOT_RUN.

## Mixed periodic and bulk traffic

See [Schedule direct periodic and bulk USB traffic in one host calendar](spec/mixed_calendar.md). Runtime qualification remains NOT_RUN.

## Hub and direct calendar

See [Schedule hub splits and direct USB transfers on a shared microframe clock](spec/hub_calendar.md). Runtime qualification remains NOT_RUN.

## High bandwidth ISO

See [Handle high bandwidth isochronous microframes on USB host and responder](spec/iso_groups.md). Runtime qualification remains NOT_RUN.

## High bandwidth interrupt

See [Schedule high bandwidth USB interrupt traffic with persistent data toggles](spec/interrupt_slots.md). Runtime qualification remains NOT_RUN.

## Full-speed suspend and resume

See [Support host initiated full speed USB suspend and resume](spec/fs_suspend_resume.md). Runtime qualification remains NOT_RUN.

## Full-speed remote wakeup

See [Support device initiated USB remote wakeup on direct full speed links](spec/fs_remote_wakeup.md). Runtime qualification remains NOT_RUN.

## High-speed suspend and resume

See [Suspend and resume direct USB High-speed links without retraining](spec/hs_suspend_resume.md). Runtime qualification remains NOT_RUN.

## High-speed remote wakeup

See [Support device initiated remote wakeup on direct USB High-speed links](spec/hs_remote_wakeup.md). Runtime qualification remains NOT_RUN.

## Downstream selective suspend and host resume

See [Implement USB hub selective suspend and host resume](spec/hub_port_suspend.md). Runtime qualification remains NOT_RUN.

## Hub port wake and status interrupt

See [Report USB hub port wake on the status interrupt endpoint](spec/hub_status_interrupt.md). Runtime qualification remains NOT_RUN.

## Downstream reset and port disable

See [Implement USB hub downstream reset and port disable](spec/hub_port_reset.md). Runtime qualification remains NOT_RUN.

## Downstream hot plug and speed detection

See [Detect USB hub port attachment and speed](spec/hub_hot_plug.md). Runtime qualification remains NOT_RUN.

## Hub port power and over-current

See [Model USB hub port power groups and overcurrent status](spec/hub_port_power.md). Runtime qualification remains NOT_RUN.

## Transaction translator recovery

See [Implement USB hub transaction translator recovery](spec/hub_tt_recovery.md). Runtime qualification remains NOT_RUN.

## Global hub resume and downstream wake

See [Propagate USB hub global resume and downstream wake](spec/hub_global_resume.md). Runtime qualification remains NOT_RUN.

## High-speed reset and chirp negotiation

See [Negotiate USB high speed during direct port reset](spec/hs_reset_negotiation.md). Runtime qualification remains NOT_RUN.

## High-speed downstream repeater ports

See [Add negotiated high-speed USB downstream repeater ports](spec/hub_hs_port.md). Runtime qualification remains NOT_RUN.

## High-speed hub EOF and babble isolation

See [Isolate USB high-speed hub babble at microframe EOF](spec/hub_hs_babble.md). Runtime qualification remains NOT_RUN.

## Full-speed hub and low-speed PRE

See [Repeat full and low speed USB traffic through a full-speed hub](spec/hub_fs_repeater.md). Runtime qualification remains NOT_RUN.

## Full-speed hub EOF and repeater collisions

See [Protect USB full-speed frame boundaries and block repeater collisions](spec/hub_fs_eof_collision.md). Runtime qualification remains NOT_RUN.

## Cascaded full-speed hub global wake

See [Relay global resume through cascaded full-speed USB hubs](spec/hub_fs_global_wake.md). Runtime qualification remains NOT_RUN.

## Hub status change remote wake

See [Wake suspended USB hubs on local status changes](spec/hub_status_wake.md). Runtime qualification remains NOT_RUN.

## High-speed test modes and port indicators

See [Add USB high-speed test modes and hub port indicators](spec/hs_test_modes.md). Runtime qualification remains NOT_RUN.

## Host TT control and recovery

See [Host control and recovery of USB 2.0 transaction translators](spec/host_tt_control.md). Runtime qualification remains NOT_RUN.

## Self-powered hubs with unswitched USB VBUS

See [unswitched VBUS profile](spec/hub_unswitched_power.md). Runtime qualification remains NOT_RUN.

## USB 2.0 Set Hub Descriptor

See [Set Hub Descriptor over USB 2.0 EP0](spec/hub_descriptor_update.md). Runtime qualification remains NOT_RUN.

## USB SYNCH_FRAME

Request, report and observe per-endpoint implicit pattern anchors on full- and high-speed links. See [SYNCH_FRAME](spec/synch_frame.md).
