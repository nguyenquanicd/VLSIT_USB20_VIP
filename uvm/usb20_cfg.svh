class usb20_cfg extends uvm_object;
  `uvm_object_utils(usb20_cfg)
  virtual usb20_if vif;
  uvm_active_passive_enum mode=UVM_PASSIVE;
  int unsigned max_cycles=200000;
  bit [15:0] bulk_in_mask=0,bulk_out_mask=0;
  bit monitor_hs=0,monitor_lpm=0,monitor_low_speed=0,monitor_swap_ls_input=0;
  int unsigned lpm_gap_ticks=0;
  int unsigned drain_time_ns=0,decode_limit=200000;
  bit trace_en=0,en_monitor_ap=1,en_cov=1;
  virtual function void validate();
    if((monitor_hs && monitor_low_speed) || (monitor_swap_ls_input && !monitor_low_speed))
      `uvm_fatal("USB20_SPEED_CFG","Select one monitor speed and only swap physical Low-Speed inputs")
    if(vif==null || !max_cycles || !(mode inside {UVM_ACTIVE,UVM_PASSIVE}))
      `uvm_fatal("USB20_VIP_CFG","Invalid interface, mode, watchdog or decoder format")
  endfunction
  function new(string name="usb20_cfg"); super.new(name); endfunction
endclass
