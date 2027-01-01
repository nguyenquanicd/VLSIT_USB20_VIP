# USB 2.0 self-powered hub with unswitched VBUS

Set `hub.self_powered` before calling `hub.configure_hub_status(ep, descriptor, 1, 0)`. The fourth argument selects unswitched physical VBUS. Keep the USB 2.0 logical power mode in `wHubCharacteristics` at 00b or 01b and advertise global or per-port over-current reporting. Use zero for bPwrOn2PwrGood and FFh for each PortPwrCtrlMask byte.

SET_FEATURE and CLEAR_FEATURE for PORT_POWER still control the addressed port's logical state. Use `hub.port_vbus[port]` for the attached device's VBUS input. VBUS stays available across USB configuration, deconfiguration and ClearPortFeature(PORT_POWER) while the local supply and the protection circuit allow it. A port in Powered-off clears its connection and cancels downstream work. After SET_FEATURE(PORT_POWER), a connected device goes through the existing attach debounce and port reset before routing resumes.

Use `set_hub_local_power_lost` for loss and restoration of the local supply. An over-current circuit removes VBUS and powers off all ports it protects. With global reporting, call `set_hub_overcurrent(0, active)` and inspect hub status changes. With per-port reporting, pass a representative port and use `set_hub_port_groups` to share protection circuits. The unswitched profile uses the fault group for physical protection, so ports in separate fault groups retain power when an unrelated circuit trips. When the source or circuit recovers, physical VBUS returns automatically. The host must set PORT_POWER to restart each affected port. Bus reset clears logical state and change latches. Fixture reset also clears the injected supply and over-current conditions.

```systemverilog
logic [31:0] descriptor[$];
descriptor = '{9, 8'h29, 2, 8'h09, 0, 0, 0, 0, 8'hff};
hub.self_powered = 1;
if (!hub.configure_hub_status(1, descriptor, 1, 0))
  $fatal(1, "Invalid unswitched USB hub descriptor");
```

See [USB 2.0 §11.11](https://www.seriesten.org/docs/protocols/USB_2.0_Specification.pdf#page=363).

Runtime qualification remains NOT_RUN.
