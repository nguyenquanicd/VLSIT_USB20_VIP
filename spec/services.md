# USB20 sequenced operations

Use usb20_service_types::periodic_ep or reservation_t for scheduling. Inspect returned PID, descriptor, schedule and missed-slot fields even on successful command dispatch. Endpoint NAK and STALL are protocol replies. Configure speed and timing before starting the host.

## Example inside a UVM task

```systemverilog
usb20_enumerate_device_seq s = new();
s.command.p_new_addr=5;
s.command.p_recovery_ticks=5000;
s.start(agent.sequencer);
```

[Service commands](../uvm/usb20_services.svh)

| Sequence | Inputs | In/out | Outputs |
|---|---|---|---|
| usb20_host_packet_seq | p_pid, p_addr, p_ep, p_frame_no, p_data | — | — |
| usb20_host_transaction_seq | p_token, p_addr, p_ep, p_toggle, p_low_speed_via_hub | p_data | p_response_pid |
| usb20_control_request_seq | p_addr, p_setup_bytes, p_max_packet, p_low_speed_via_hub | p_data | p_ok |
| usb20_detect_chirps_seq | p_min_ticks, p_max_ticks, p_timeout_ticks | — | p_locked |
| usb20_enumerate_device_seq | p_new_addr, p_recovery_ticks | — | p_device_desc, p_config_desc, p_success |
| usb20_run_periodic_seq | p_frames, p_ticks_per_slot | p_schedule | — |
| usb20_host_negotiate_seq | p_min_k, p_timeout_ticks, p_chirp_ticks, p_pairs | — | p_success |
| usb20_host_reset_negotiate_seq | p_reset_time, p_root_port | — | p_status |
| usb20_split_phase_seq | p_hub, p_port_no, p_addr, p_ep, p_token, p_complete, p_bulk, p_slow, p_toggle | p_payload | p_pid |
| usb20_class_request_seq | p_addr, p_mps, p_iface, p_value, p_length, p_request, p_rd | p_data | p_ok |
| usb20_hid_get_report_seq | p_addr, p_mps, p_iface, p_length, p_kind, p_id | — | p_data, p_ok |
| usb20_cdc_line_coding_seq | p_addr, p_mps, p_iface, p_baud, p_stops, p_parity, p_width | — | p_ok |
| usb20_periodic_split_seq | p_hub, p_port_no, p_addr, p_ep, p_iso, p_rd, p_slow, p_toggle, p_slot_ticks, p_complete_slots | p_payload | p_result |
| usb20_split_calendar_seq | p_frames, p_first_frame, p_slot_ticks | p_entries | p_status |

## Dependent operations

Queue distinct usb20_item instances or the corresponding command classes (replace the final _seq with _cmd) in usb20_chain_seq.requests. The sequence locks the sequencer, clones each request and stores the completed copy in results. Override prepare_step to consume earlier results before sending the next request. first_error is zero based and defaults to −1. Set stop_on_error to zero to continue after a device error. Reset or watchdog abort always stops the chain.

Each service uses the existing active driver's hooks and watchdog. Configure all arguments explicitly. Use command.completion and command.status first. Output and in/out arguments may be stale after cancellation. Inspect protocol fields for device outcomes. Sequencer ownership does not imply a continuous chip select or a bus lock.


Runtime qualification remains deferred.


## High-speed PING and packet CRC

The decoder checks CRC5 for token and SPLIT fields and CRC16 for data including zero-length packets. Use usb20_ping_seq on the high-speed host. Set command.p_addr, command.p_ep and retry_limit. Only NAK triggers a retry. history contains returned PIDs in attempt order. ACK is 2, NAK is 10 and STALL is 14. Check command.completion first. The device responder uses stalled and ping_busy per endpoint and ignores isochronous OUT PING. A PING leaves the DATA toggle unchanged.


## Bulk transfers

See [host retries, endpoint queues and passive observation](bulk.md).


## Downstream USB ports

See [transaction translator wiring and completion handling](downstream.md).

## Alternate settings

See [interface selection](interfaces.md) for GET_INTERFACE, SET_INTERFACE and descriptor-based endpoint routing.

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
