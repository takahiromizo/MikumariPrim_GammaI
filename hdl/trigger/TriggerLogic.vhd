library IEEE, mylib;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_MISC.ALL;

library mylib;
use mylib.defTriggerBlock.all;

entity TriggerLogic is
  generic(
    kNumMiku   : integer:= 16
    );
  port(
    -- System --
    clk        : in  std_logic;
    
    -- Gate --
    GatePulse  : in  std_logic_vector(kNumMiku-1 downto 0);
    
    -- Trigger pulse --
    Trigger    : out std_logic
  );
end TriggerLogic;

architecture RTL of TriggerLogic is

  signal scatterer           : std_logic;
  signal absorber            : std_logic_vector(kNumMiku-2 downto 0);
  signal reg_trigger         : std_logic;


begin
  -- =============================================================
  --                              body
  -- =============================================================
  
  scatterer    <= GatePulse(0);
  absorber     <= GatePulse(kNumMiku-1 downto 1);
  
  Trigger      <= reg_trigger;
  
  u_logic : process(clk)
  begin
    if(clk'event and clk = '1') then
      reg_trigger  <= scatterer and or_reduce(absorber);
    end if;
  end process;
  
end RTL;