class usb20_item extends uvm_sequence_item;
  `uvm_object_utils(usb20_item)
  rand bit [3:0] pid;
  rand bit [6:0] addr;
  rand bit [3:0] ep;
  logic [31:0] result;
  bit aborted;
  bit extended_mode;
  bit capture;
  logic [31:0] words[$], masks[$], responses[$];
  int unsigned status;
  int unsigned opt_pid = 3;
  int unsigned opt_addr = 0;
  int unsigned opt_ep = 0;
  int unsigned opt_frame_number = 0;
  int unsigned opt_reset_bits = 0;
  function new(string name="usb20_item");
    super.new(name);
    pid=2;
  endfunction
endclass

class usb20_sample extends uvm_sequence_item;
  `uvm_object_utils(usb20_sample)
  logic dp_out;
  logic dm_out;
  logic oe;
  logic dp_in;
  logic dm_in;
  time stamp;
  function new(string name="usb20_sample"); super.new(name); endfunction
endclass
