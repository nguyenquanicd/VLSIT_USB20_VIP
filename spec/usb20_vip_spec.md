# USB 2.0 legacy single-request contract

Full-speed digital D+/D- transmitter for ACK, NAK, STALL and token packets with CRC5 and NRZI stuffing. Single-request API excludes DATA packets, host scheduling, high speed, PHY timing, receive and enumeration.

Drive pins (name and optional width) — dp_out dm_out oe. Sense pins — dp_in dm_in.
Request fields — pid:4 addr:7 ep:4. Default example — `pid=2;`.

Supply clk and active-low rst_n. The active driver begins on falling edges. One tick is one clk period. Configure serial timing through clk and the fields above. Use one clock period per CAN or USB bit and two per SPI or I2S bit. Connect split output enables to external pad logic. A low-drive request on an open-drain bus pulls the line low, otherwise release it. Bind passive observations to the corresponding interface pins externally.

The sequence retains the request object. Inspect its aborted flag and 32-bit result after completion. The result holds read samples for implemented read paths. Unsupported responses are outside this draft. The monitor publishes one sample per rising edge outside reset. Coverage samples the low bit of dp_out and dp_in. The assertion in requirements.csv is a proposed check only.

No approved baseline. Specification intake, protocol and independent DUT research, trace planning, architecture review and qualification remain pending.

See [block transfers](block_api.md) for extended behavior.
