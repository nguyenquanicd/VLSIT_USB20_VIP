// Expected constructor values only. No DUT behavior.
class usb20_counterpart;
  static function bit matches(input usb20_item item);
    return {item.pid, item.addr, item.ep} === 15'd4096;
  endfunction
endclass
