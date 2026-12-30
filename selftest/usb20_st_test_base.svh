class usb20_st_test_base;
  static function void check_defaults();
    usb20_item item=new();
    if (!usb20_counterpart::matches(item)) $fatal(1,"Default request changed");
  endfunction
endclass
