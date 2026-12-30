# USB 2.0 · HID and CDC control responses plus high-speed hub translation

## Usage

Interface requests support HID reports, idle and protocol, CDC line coding and line state. Key reports by (interface << 16) + (report type << 8) + ID. Enable split_hub and set hub_address on a high-speed responder. Start splits publish a request indexed by route_key(port,address,endpoint,read). Queue packet objects at translated[key] for complete splits. An empty route returns NYET. delay_cycles defers completion by that many attempts. ISO OUT fragments assemble before publication and ISO IN returns MDATA until the final packet.

## Integration

Supply the downstream outcome for each route. This packet interface does not instantiate a physical downstream USB bus.

Use sim/usb20_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/usb20_responder_if.sv](../hdl/usb20_responder_if.sv)

See [combined transfers](combinations.md), [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — USB 2.0 chapters 7–9. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.
