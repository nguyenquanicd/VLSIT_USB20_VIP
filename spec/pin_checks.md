# Pin checker inventory

The [requirements table](requirements.csv) lists the concurrent assertions and cover properties in the [base checker](../hdl/usb20_checker.sv). Each row includes the property label, expression and disable condition. The first two columns retain the original baseline IDs and kinds. Status records runtime execution only. All entries remain NOT_RUN.

Enable the additional checks before releasing reset by setting the checker instance's strict_pins bit to one. For a base interface instance named bus use the following in the surrounding testbench.

~~~systemverilog
initial bus.u_checker.strict_pins = 1'b1;
~~~

Leave the bit clear for the original configuration and intentional fault injection. All properties sample on the rising reference clock. A trigger cover counts opportunities for a conditional check. It cannot establish successful completion of the consequent. These properties apply to the base interface instance. Compile-time alternatives and wide interfaces need their own signal mappings.

Use a digital differential pair. Check output enable and exclude simultaneous high levels while driving. Both low levels remain available for SE0.

| Additional assertion | Trigger | Required result |
|---|---|---|
| a_usb20_enable | `(1)` | Same sample `(!$isunknown(oe))` |
| a_usb20_se1 | `(oe)` | Same sample `(!(dp_out && dm_out))` |
