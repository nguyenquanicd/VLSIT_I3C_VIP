// Expected constructor values only. No DUT behavior.
class i3c_counterpart;
  static function bit matches(input i3c_item item);
    return {item.addr, item.data} === 15'd8357;
  endfunction
endclass
