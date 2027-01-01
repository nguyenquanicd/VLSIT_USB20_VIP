# USB 2.0 SYNCH_FRAME

Call `get_synch_frame(addr, endpoint_address, mps, frame, status)` on the host or run `usb20_get_synch_frame_seq`. The endpoint address includes direction in bit 7. The request uses the control pipe at endpoint zero and returns an 11-bit classic frame number. Status 0 indicates a valid response, 1 invalid host arguments, and 2 a failed control transfer or malformed frame value.

Opt in on the responder by setting a bit in `synch_frame_in` or `synch_frame_out` for a nonzero isochronous endpoint. The endpoint must be active in a configured device. Configuration selection and alternate setting changes arm the affected endpoints to begin a new implicit pattern on the next observed classic frame. Use `rearm_synch_frame` to start a new pattern on a configured endpoint without changing the alternate setting. Schedule pattern payloads against the captured frame. Once established, the anchor remains constant until the endpoint is rearmed or reset.

For high speed, supply SOFs with the classic frame number repeated over its eight microframes. The responder qualifies the first change in the number as a frame boundary and does not use repeated SOFs of the same number as new boundaries. Start the SOF stream early enough to observe that change. Full-speed tracking starts with the first SOF. A request before the anchor is established, for an unsupported endpoint or outside the configured state returns STALL. Bus reset clears the anchors and SOF history.

The passive UVM monitor publishes `usb20_synch_frame_event` on `synch_frames` after the data and OUT status stages are acknowledged. Each observation carries the device address, endpoint address and reported frame.

[USB 2.0 specification §9.4.11](https://eater.net/downloads/usb_20.pdf#page=288)
