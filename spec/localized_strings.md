# USB 2.0 localized string descriptors

Register a descriptor on the device responder with `configure_string_descriptor(index, langid, bytes, writable)` before `serve()`. Supply the complete type 03h descriptor, including bLength and bDescriptorType, with the string encoded as little-endian UTF-16 code units. The responder checks byte range, header and length, and rejects unpaired surrogates. A descriptor can contain up to 126 UTF-16 code units.

Once localized strings are registered, GET_DESCRIPTOR for type 03h selects the exact index and LANGID. Request index zero with wIndex zero to read the generated list of registered LANGIDs. The responder truncates the returned bytes to wLength. An unavailable index or language receives STALL. Devices configured only with the original `descriptors` table keep their index-based string lookup.

~~~systemverilog
// Same string index, independently configurable in two languages.
if(!peer.configure_string_descriptor(1,16'h0409,'{6,3,8'h48,0,8'h69,0},1) ||
   !peer.configure_string_descriptor(1,16'h040c,'{6,3,8'h53,0,8'h56,0}))
  $fatal(1,"Invalid string descriptors");
~~~

## Host discovery

Use `usb20_if.read_string_descriptor` or `usb20_read_string_descriptor_seq` to read a complete descriptor through EP0. Pass index zero and LANGID zero to obtain the advertised LANGIDs. Pass a nonzero string index and the selected LANGID to obtain the UTF-16 code units in wire order. The host preserves surrogate pairs as two code units.

~~~systemverilog
usb20_read_string_descriptor_seq read_string=new();
logic [15:0] selected_language;

read_string.command.p_addr=device_address;
read_string.command.p_max_packet=ep0_max_packet;
read_string.start(agent.sequencer);
if(read_string.command.status!=0)
  $fatal(1,"USB LANGID discovery failed");
selected_language=read_string.command.p_units[0];

read_string.command.p_index=1;
read_string.command.p_langid=selected_language;
read_string.start(agent.sequencer);
if(read_string.command.status!=0)
  $fatal(1,"USB localized string read failed");
~~~

Use the endpoint's active packet size. The service uses the existing full-speed, high-speed or low-speed control path. Set `p_low_speed_via_hub` for the full-speed hub PRE path and `p_in_nak_retries` to allow additional IN attempts per packet. A successful operation returns status 0. Status 1 means invalid inputs or bus state, status 2 means the control transfer did not complete, and status 3 means the descriptor failed layout, LANGID or UTF-16 checks. The returned queue is empty on handled failures. For reset or timeout in UVM, use the driver's inherited completion status before consuming the queue.

## Updating an opted-in string

Only entries registered with `writable=1` accept standard SET_DESCRIPTOR. The host specifies recipient Device, type 03h, the existing string index and its LANGID. Use the helper `set_string_descriptor` on `usb20_if` or send the equivalent setup through `usb20_control_request_cmd`. Use the active EP0 maximum packet size. An addressed or configured device can accept the request.

~~~systemverilog
usb20_control_request_cmd command=new();
command.p_setup_bytes={16'd6,16'h0409,16'h0301,16'h0700};
command.p_data='{6,3,8'h4f,0,8'h4b,0};
~~~

The target accumulates DATA OUT across EP0 packets, acknowledges a duplicate data toggle without appending the payload again, and validates the complete replacement. A premature status IN or a malformed descriptor stalls the request. A new SETUP or reset before status discards the pending replacement. The replacement becomes visible before the first successful zero-length status response is sent. Retried status packets do not apply it again. Updating one string leaves the other languages, the LANGID table and the active device configuration available. Committed descriptors persist across link reset in this bench model.

This implements the optional standard SET_DESCRIPTOR path for registered string descriptors. Configure device and configuration descriptors using their existing responder APIs. Runtime qualification remains NOT_RUN.

[USB 2.0 specification, GET_DESCRIPTOR](https://eater.net/downloads/usb_20.pdf#page=281) · [SET_DESCRIPTOR](https://eater.net/downloads/usb_20.pdf#page=285) · [String descriptors](https://eater.net/downloads/usb_20.pdf#page=301)
