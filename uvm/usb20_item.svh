class usb20_item extends uvm_sequence_item;
  `uvm_object_utils(usb20_item)
  rand bit [3:0] pid;
  rand bit [6:0] addr;
  rand bit [3:0] ep;
  logic [31:0] result;
  bit aborted;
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
