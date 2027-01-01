# USB 2.0 dual-speed device descriptors

Before `usb20_responder_if.serve()`, call `configure_dual_speed(fs_device, hs_device)` with two complete USB 2.0 Device descriptors. Upload each speed's configurations with `add_speed_configuration(hs, index, bytes)`. Configuration inputs use descriptor type 2. Register consecutive indices starting at zero until each speed's declared configuration count is complete. These methods return one on success. Continue using the existing USB link speed, reset and chirp settings.

The Device descriptors must have the same vendor, product, release and string indices. The class, subclass, protocol, EP0 packet size and configuration count may differ. Use 64 bytes for HS EP0 and 8, 16, 32 or 64 bytes for FS EP0. Set bcdUSB to 0201h or newer on any speed profile that advertises [BOS capabilities](lpm.md#bos-capability-advertisement-and-discovery). Each speed may reuse configuration values from the other speed. Within each speed, configuration values must be unique.

| GET_DESCRIPTOR type | Responder data |
| --- | --- |
| 1, Device | The current speed's registered Device descriptor. |
| 2, Configuration | The current speed's configuration at the requested index. |
| 6, Device Qualifier | The other speed's class, EP0 and configuration-count fields, derived from its Device descriptor. |
| 7, Other-Speed Configuration | The other speed's complete configuration, with the top-level descriptor type changed to 7 on the wire. |

Type 6 and type 1 require index zero. All four responses honor the host's requested length. The active speed also selects EP0 packet size, the configuration and alternate-setting map, and the per-configuration remote wakeup bit. Changing speed through reset starts with configuration zero. Other-speed requests do not activate or install the returned configuration.

Existing registrations for strings and other descriptors continue through the ordinary descriptor table. Devices using the original single-speed profile continue through their configured descriptors. An unregistered qualifier or other-speed descriptor returns STALL. The raw host `control_request` can issue descriptor requests with setup values `16'h0600` and `16'h0700 | index` for the two new descriptor types.

## Host discovery

Call `discover_other_speed` once the device has a nonzero address. Supply the EP0 maximum packet size of the current link. The task reads and validates the Device Qualifier, then requests each Other-Speed Configuration header and its full descriptor body. It checks header consistency, interface and endpoint layout, and uniqueness of configuration values within the returned set.

The result contains the raw qualifier, flattened type-7 configuration bytes, descriptor lengths and configuration values in index order. The active host interface map and selected device configuration stay unchanged. Use the configuration lengths to index the flattened queue.

| Status | Meaning |
| --- | --- |
| 0 | All advertised other-speed configurations were read. |
| 1 | Address or current-speed EP0 size is invalid. |
| 2 | A control transfer failed, including STALL from a device without a qualifier. |
| 3 | A qualifier or configuration is malformed, inconsistent or duplicated. |

On failure, the configuration output retains only complete descriptors already accepted. The qualifier output contains the bytes returned by its transfer.

~~~systemverilog
import usb20_vip_pkg::*;
task automatic inspect_other_speed(usb20_agent agent, bit [6:0] addr, int unsigned ep0_size);
  usb20_discover_other_speed_seq seq=new();
  seq.command.p_addr=addr;
  seq.command.p_mps=ep0_size;
  seq.start(agent.sequencer);
  if(seq.command.p_status)
    $error("Other-speed discovery status %0d",seq.command.p_status);
endtask
~~~

Protocol reference [USB 2.0 Specification, §§9.2.6.6, 9.6.2 and 9.6.4](https://www.usb.org/document-library/usb-20-specification).

Runtime qualification remains NOT_RUN.
