class usb20_cfg extends uvm_object;
  `uvm_object_utils(usb20_cfg)
  virtual usb20_if vif;
  uvm_active_passive_enum mode=UVM_PASSIVE;
  int unsigned max_cycles=200000;
  function new(string name="usb20_cfg"); super.new(name); endfunction
endclass
