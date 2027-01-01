# USB 2.0 · SOF scheduling with multiple periodic hub routes

## Usage

Fill reservation_t entries and call split_calendar(entries,frames,first_frame,slot_ticks,status). period and phase are in frames. attempts reserves completion microframes. Set missed to zero at initialization. The scheduler serializes entire chains in descriptor order, issues SOF every microframe, fragments ISO OUT, reassembles ISO IN and updates interrupt toggles on success. Inspect result and missed per endpoint. Status 2 indicates slot overrun.

## Integration

The scheduler owns the link. Reserve enough bandwidth and use the correct HS bit tick. Oversubscribed endpoints report missed reservations.

Use sim/usb20_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/usb20_block.svh](../hdl/usb20_block.svh)

See [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — USB 2.0 chapters 7–9. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## HID and CDC control responses plus high-speed hub translation

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.

## Configuration discovery

See [enumeration](enumeration.md) for descriptor inventory, deferred selection, switching by value and unconfiguration with readback.

## Split reservation planning

Use [plan_splits](split_planning.md) to place fixed and movable routes before running split_calendar.

## Endpoint queue limits and retries

See [token recovery and bounded IN admission](token_recovery.md) for missing handshakes, duplicate data and endpoint counters.

## Bulk scheduling

See [Schedule direct USB bulk pipes round robin with independent retries](bulk_round_robin.md). Runtime qualification remains NOT_RUN.

## Mixed periodic and bulk traffic

See [Schedule direct periodic and bulk USB traffic in one host calendar](mixed_calendar.md). Runtime qualification remains NOT_RUN.

## Hub and direct calendar

See [Schedule hub splits and direct USB transfers on a shared microframe clock](hub_calendar.md). Runtime qualification remains NOT_RUN.

## High bandwidth ISO

See [Handle high bandwidth isochronous microframes on USB host and responder](iso_groups.md). Runtime qualification remains NOT_RUN.

## High bandwidth interrupt

See [Schedule high bandwidth USB interrupt traffic with persistent data toggles](interrupt_slots.md). Runtime qualification remains NOT_RUN.

## Full-speed suspend and resume

See [Support host initiated full speed USB suspend and resume](fs_suspend_resume.md). Runtime qualification remains NOT_RUN.

## Full-speed remote wakeup

See [Support device initiated USB remote wakeup on direct full speed links](fs_remote_wakeup.md). Runtime qualification remains NOT_RUN.

## High-speed suspend and resume

See [Suspend and resume direct USB High-speed links without retraining](hs_suspend_resume.md). Runtime qualification remains NOT_RUN.

## High-speed remote wakeup

See [Support device initiated remote wakeup on direct USB High-speed links](hs_remote_wakeup.md). Runtime qualification remains NOT_RUN.

## Downstream selective suspend and host resume

See [Implement USB hub selective suspend and host resume](hub_port_suspend.md). Runtime qualification remains NOT_RUN.

## Hub port wake and status interrupt

See [Report USB hub port wake on the status interrupt endpoint](hub_status_interrupt.md). Runtime qualification remains NOT_RUN.

## Downstream reset and port disable

See [Implement USB hub downstream reset and port disable](hub_port_reset.md). Runtime qualification remains NOT_RUN.

## Downstream hot plug and speed detection

See [Detect USB hub port attachment and speed](hub_hot_plug.md). Runtime qualification remains NOT_RUN.

## Hub port power and over-current

See [Model USB hub port power groups and overcurrent status](hub_port_power.md). Runtime qualification remains NOT_RUN.

## Transaction translator recovery

See [Implement USB hub transaction translator recovery](hub_tt_recovery.md). Runtime qualification remains NOT_RUN.

## Global hub resume and downstream wake

See [Propagate USB hub global resume and downstream wake](hub_global_resume.md). Runtime qualification remains NOT_RUN.

## High-speed reset and chirp negotiation

See [Negotiate USB high speed during direct port reset](hs_reset_negotiation.md). Runtime qualification remains NOT_RUN.

## High-speed downstream repeater ports

See [Add negotiated high-speed USB downstream repeater ports](hub_hs_port.md). Runtime qualification remains NOT_RUN.

## High-speed hub EOF and babble isolation

See [Isolate USB high-speed hub babble at microframe EOF](hub_hs_babble.md). Runtime qualification remains NOT_RUN.

## Full-speed hub and low-speed PRE

See [Repeat full and low speed USB traffic through a full-speed hub](hub_fs_repeater.md). Runtime qualification remains NOT_RUN.

## Full-speed hub EOF and repeater collisions

See [Protect USB full-speed frame boundaries and block repeater collisions](hub_fs_eof_collision.md). Runtime qualification remains NOT_RUN.

## Cascaded full-speed hub global wake

See [Relay global resume through cascaded full-speed USB hubs](hub_fs_global_wake.md). Runtime qualification remains NOT_RUN.

## Hub status change remote wake

See [Wake suspended USB hubs on local status changes](hub_status_wake.md). Runtime qualification remains NOT_RUN.

## High-speed test modes and port indicators

See [Add USB high-speed test modes and hub port indicators](hs_test_modes.md). Runtime qualification remains NOT_RUN.

## Host TT control and recovery

See [Host control and recovery of USB 2.0 transaction translators](host_tt_control.md). Runtime qualification remains NOT_RUN.
