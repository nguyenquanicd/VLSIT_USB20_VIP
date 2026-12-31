# USB 2.0 · HID and CDC control responses plus high-speed hub translation

## Usage

Interface requests support HID reports, idle and protocol, CDC line coding and line state. Key reports by (interface << 16) + (report type << 8) + ID. Enable split_hub and set hub_address on a high-speed responder. Start splits publish a request indexed by route_key(port,address,endpoint,read). For unattached ports queue packet objects at translated[key] for complete splits. An empty route returns NYET. delay_cycles defers completion by that many attempts. ISO OUT fragments assemble before publication and ISO IN returns MDATA until the final packet.

## Integration

Attach usb20_tt_port per digital downstream bus or supply manual outcomes for unconnected routes. Set STREAM_ISO for incremental forwarding and schedule one ISO OUT fragment per microframe.

Use sim/usb20_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/usb20_responder_if.sv](../hdl/usb20_responder_if.sv)

See [combined transfers](combinations.md), [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — USB 2.0 chapters 7–9. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## Downstream USB ports

See [transaction translator wiring and completion handling](downstream.md).

## Alternate settings

See [interface selection](interfaces.md) for GET_INTERFACE, SET_INTERFACE and descriptor-based endpoint routing.

## Configuration discovery

See [enumeration](enumeration.md) for descriptor inventory, deferred selection, switching by value and unconfiguration with readback.

## High bandwidth ISO

See [Handle high bandwidth isochronous microframes on USB host and responder](iso_groups.md). Runtime qualification remains NOT_RUN.

## High bandwidth interrupt

See [Schedule high bandwidth USB interrupt traffic with persistent data toggles](interrupt_slots.md). Runtime qualification remains NOT_RUN.

## Full-speed suspend and resume

See [Support host initiated full speed USB suspend and resume](fs_suspend_resume.md). Runtime qualification remains NOT_RUN.

## Full-speed remote wakeup

See [Support device initiated USB remote wakeup on direct full speed links](fs_remote_wakeup.md). Runtime qualification remains NOT_RUN.
