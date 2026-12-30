package usb20_passive_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import usb20_vip_pkg::*;
  `include "uvm_macros.svh"
  class usb20_passive extends uvm_env;
    `uvm_component_utils(usb20_passive)
    usb20_agent agent;
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      usb20_cfg cfg;
      super.build_phase(phase);
      cfg=new();
      if(!uvm_config_db #(virtual usb20_if)::get(this,"","vif",cfg.vif))
        `uvm_fatal("VIF","Set vif at the environment instance")
      cfg.mode=UVM_PASSIVE;
      uvm_config_db #(usb20_cfg)::set(this,"agent","cfg",cfg);
      agent=usb20_agent::type_id::create("agent",this);
    endfunction
    
  endclass
endpackage
