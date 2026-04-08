library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_unsigned.all;

library mylib;
use mylib.defBCT.all;

package defTriggerBlock is

  constant kNumChBit           : integer := 4;  -- [bit]
  constant kDelayBit           : integer := 4;  -- [bit]
  constant kPulseWidthBit      : integer := 4;
  constant kWidthSRBit         : integer := 32; -- [bit]
  constant kWrReqBit           : integer := 1;  -- [bit]
  constant kRdReqBit           : integer := 1;  -- [bit]

  -- Local Address ------------------------------------
  constant kChSelection        : LocalAddressType := x"000"; -- W/R, [3:0], ch selection to prepare for delay/width
  constant kSetDelay           : LocalAddressType := x"010"; -- W/R, [3:0], Delay [clock]
  constant kSetPulseWidth      : LocalAddressType := x"020"; -- W/R, [3:0], Pulse width [clock]
  constant kWriteRequest       : LocalAddressType := x"030"; -- W,   [0:0], Write request for channel fifo
  constant kReadRequest        : LocalAddressType := x"040"; -- W,   [0:0], Read request for channel fifo
  constant kRdRegSR            : LocalAddressType := x"050"; -- R,          read shift registers in each DWG

end package defTriggerBlock;
