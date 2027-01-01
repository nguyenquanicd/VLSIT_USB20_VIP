# Set Hub Descriptor over USB 2.0 EP0

On a full-speed or high-speed hub, configure its hub status endpoint and base descriptor first, then set `hub.hub_descriptor_writable=1`. Run SET_CONFIGURATION before the update. Use the host's `set_hub_descriptor(addr, max_packet, descriptor, ok)` with the hub's EP0 maximum packet size. For UVM, use `usb20_control_request_cmd` with `p_setup_bytes={16'(length),16'h0000,16'h2900,16'h0720}` and the replacement bytes in `p_data`.

The responder buffers the entire descriptor through the DATA OUT stage. An ACK of the DATA1 zero-length Status packet commits it. A retry of an OUT packet with the previous data toggle receives an ACK without appending bytes. The update stays buffered while the host retries an unacknowledged Status packet. A new SETUP or a bus reset discards a pending update. The last committed descriptor remains visible through class GET_DESCRIPTOR. A disabled profile or invalid request returns STALL in the data stage.

Use the original downstream port count and hardware characteristics. The writable fields include the compound flag, DeviceRemovable bitmap, hub controller current field and power-good delay. Keep PortPwrCtrlMask bytes at FFh. Keep the delay at zero for the unswitched VBUS profile. A changed delay applies on the next power transition and does not restart active power groups.

See [USB 2.0 §11.24.2.10](https://eater.net/downloads/usb_20.pdf#page=461).

Runtime qualification remains NOT_RUN.
