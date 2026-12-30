class usb20_driver extends uvm_driver #(usb20_item);
  `uvm_component_utils(usb20_driver)
  usb20_cfg cfg;
  function new(string name,uvm_component parent); super.new(name,parent); endfunction
  task run_phase(uvm_phase phase);
    bit done;
    cfg.vif.idle();
    forever begin
      seq_item_port.get_next_item(req);
      done=0;
      req.status=0;
      req.responses.delete();
      fork
        begin
          do cfg.vif.tick(); while(cfg.vif.rst_n!==1);
          fork
            begin
              if(req.capture)
                cfg.vif.capture_frame(req.words,req.responses,req.status);
              else if(req.extended_mode)
                cfg.vif.transfer_block(req.opt_pid, req.opt_addr, req.opt_ep, req.opt_frame_number, req.opt_reset_bits,
                                       req.words,req.masks,req.responses,req.status);
              else cfg.vif.transfer(req.pid, req.addr, req.ep, req.result);
              done=1;
            end
            wait(cfg.vif.rst_n!==1);
          join_any
          disable fork;
        end
        repeat(cfg.max_cycles) cfg.vif.sample_edge();
      join_any
      disable fork;
      req.aborted=!done;
      if(!done) begin
        req.status=4;
        cfg.vif.idle();
        `uvm_error("ABORT","Reset or timeout during request")
      end
      seq_item_port.item_done();
    end
  endtask
endclass
