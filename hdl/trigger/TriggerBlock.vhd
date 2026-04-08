library IEEE, mylib;
use IEEE.STD_LOGIC_1164.ALL;
use ieee.STD_LOGIC_UNSIGNED.ALL;
use ieee.std_logic_misc.all;
use ieee.numeric_std.all;

use mylib.defBCT.all;
use mylib.defTriggerBlock.all;

entity TriggerBlock is
  generic(
    kNumMiku        : integer:= 16;
    kNumRefPort     : integer:= 0
    );
  port(
    -- System --
    rst             : in  std_logic;
    clkSys          : in  std_logic;
    clkPar          : in  std_logic;
    
    -- Module in --
    pulseIn         : in  std_logic_vector(kNumMiku-1 downto 0); 
    
    -- Module out --
    Trigger         : out std_logic;
    DWGOut          : out std_logic_vector(kNumMiku-1 downto 0);
    DataReady       : out std_logic;
    
    -- Local bus --
    addrLocalBus    : in  LocalAddressType;
    dataLocalBusIn  : in  LocalBusInType;
    dataLocalBusOut : out LocalBusOutType;
    reLocalBus      : in  std_logic;
    weLocalBus      : in  std_logic;
    readyLocalBus   : out std_logic
  );
end TriggerBlock;

architecture RTL of TriggerBlock is
  --attribute mark_debug             : string;
  
  -- DW Generator ------------------------------------------------
  signal pulse_in                  : std_logic_vector(kNumMiku-1 downto 0);
  signal pulse_out                 : std_logic_vector(kNumMiku-1 downto 0);
  signal reg_gate_in               : std_logic_vector(kNumMiku-1 downto 0);
  
  type SRPresetArray is array (integer range kNumMiku-1 downto 0)
    of std_logic_vector(kWidthSRBit-1 downto 0);
  signal reg_sr_preset             : SRPresetArray;
  type SRArray is array (integer range kNumMiku-1 downto 0)
    of std_logic_vector(kWidthSRBit-1 downto 0);
  signal reg_sr                    : SRArray;
  
  component vio_trg
    port (
      clk        : in  std_logic;
      probe_out0 : out std_logic_vector(3 downto 0);
      probe_out1 : out std_logic_vector(3 downto 0);
      probe_out2 : out std_logic_vector(3 downto 0);
      probe_out3 : out std_logic_vector(3 downto 0)
    );
  end component;
  
  -- Trigger -----------------------------------------------------
  signal trg                       : std_logic;
  
  -- channel buffer ----------------------------------------------
  signal bufwe_sr2chfifo           : std_logic_vector(kNumMiku-1 downto 0);
  signal bufd_sr2chfifo            : SRArray;
  signal we_chfifo                 : std_logic_vector(kNumMiku-1 downto 0);
  signal shift_reg                 : std_logic_vector(1 downto 0);
  signal we_flag                   : std_logic;
  signal re_chfifo                 : std_logic_vector(kNumMiku-1 downto 0);
  signal rv_raw_chfifo             : std_logic_vector(kNumMiku-1 downto 0);
  signal read_valid                : std_logic_vector(kNumMiku-1 downto 0);
  
  -- fifo control --
  signal din_chfifo                : SRArray;
  signal dout_chfifo               : SRArray;
  
  signal full_fifo                 : std_logic_vector(kNumMiku-1 downto 0);
  signal pgfull_fifo               : std_logic_vector(kNumMiku-1 downto 0);
  signal full_flag, pgfull_flag    : std_logic;
  
  signal empty_all_chfifo          : std_logic;
  signal empty_fifo                : std_logic_vector(kNumMiku-1 downto 0);
  signal empty_flag                : std_logic;
  signal dready_fifo               : std_logic;
  
  signal rd_req                    : std_logic_vector(kNumMiku-1 downto 0);
  signal ready_sr                  : std_logic_vector(kNumMiku-1 downto 0);
  
  COMPONENT channel_buffer_sr
  PORT (
    rst        : IN  STD_LOGIC;
    wr_clk     : IN STD_LOGIC;
    rd_clk     : IN STD_LOGIC;
    din        : IN  STD_LOGIC_VECTOR(kWidthSRBit-1 DOWNTO 0);
    wr_en      : IN  STD_LOGIC;
    rd_en      : IN  STD_LOGIC;
    dout       : OUT STD_LOGIC_VECTOR(kWidthSRBit-1 DOWNTO 0);
    full       : OUT STD_LOGIC;
    empty      : OUT STD_LOGIC;
    valid      : OUT STD_LOGIC;
    prog_full  : OUT STD_LOGIC
    );
  END COMPONENT;
  
  signal sr_ref                    : std_logic_vector(kWidthSRBit-1 downto 0);
  
  -- Local bus controll ------------------------------------------
  signal state_lbus                : BusProcessType;
  signal ch_sel                    : std_logic_vector(kNumChBit-1 downto 0);
  type DelayArray is array (integer range kNumMiku-1 downto 0)
    of std_logic_vector(kDelayBit-1 downto 0);
  signal delay_array               : DelayArray;
  type PulseWidthArray is array (integer range kNumMiku-1 downto 0)
    of std_logic_vector(kPulseWidthBit-1 downto 0);
  signal width_array               : PulseWidthArray;
  signal write_req                 : std_logic;
  signal reg_pulse_pos             : SRArray;
  
  attribute mark_debug : string;
  attribute mark_debug of pulse_in        : signal is "true";
  attribute mark_debug of pulse_out       : signal is "true";
  attribute mark_debug of trg             : signal is "true";
  attribute mark_debug of delay_array     : signal is "true";
  attribute mark_debug of width_array     : signal is "true";
  attribute mark_debug of empty_fifo      : signal is "true";
  

begin
  -- =============================================================
  --                              body
  -- =============================================================
  Trigger   <=  trg;
  DWGOut    <=  pulse_out;
  DataReady <=  dready_fifo;
  pulse_in  <=  pulseIn;
  
  --u_VIO : vio_trg
  --  port map(
  --    clk         => clkPar,
  --    probe_out0  => delay_array(0),
  --    probe_out1  => width_array(0),
  --    probe_out2  => delay_array(1),
  --    probe_out3  => width_array(1)
  --    );
  
  -- pre-set shift registers / delay/width generator ------------------------
  gen_set_sr : for i in 0 to kNumMiku-1 generate
    u_set_sr : process(clkPar)
    begin
      if(clkPar'event and clkPar = '1') then
        for j in 0 to kWidthSRBit-1 loop
          if(j < unsigned(delay_array(i))) then
            reg_sr_preset(i)(kWidthSRBit-1-j) <= '0';
          else
            if(j < to_integer(unsigned(delay_array(i))) + to_integer(unsigned(width_array(i)))) then
              reg_sr_preset(i)(kWidthSRBit-1-j) <= '1';
            else
              reg_sr_preset(i)(kWidthSRBit-1-j) <= '0';
            end if;
          end if;
        end loop;
      end if;
    end process;
    
    u_dwg : entity mylib.DWGenerator
      generic map(
        kWidthSR        => kWidthSRBit
        )
      port map(
        clk             => clkPar,
    
        -- Module input
        sigIn           => pulse_in(i),
        regSRPreset     => reg_sr_preset(i),
    
        -- Module output
        sigOut          => pulse_out(i)
        );
    
    u_reg_sr : process(clkPar)
    begin
      if(clkPar'event and clkPar = '1') then  
        reg_sr(i)  <= reg_sr(i)(kWidthSRBit-2 downto 0) & pulse_out(i);
      end if;
    end process; 
    
  end generate;
    
  reg_gate_in  <= pulse_out;    
  
  -- Trigger logic ----------------------------------------------------------
  u_logic : entity mylib.TriggerLogic
  generic map(
    kNumMiku        => kNumMiku
    )
  port map(
    -- System --
    clk             => clkPar,
    
    -- Gate --
    GatePulse       => reg_gate_in,
    
    -- Trigger pulse --
    Trigger         => trg
    );
  
  
  u_set_ref : process(clkPar)
  begin
    if(clkPar'event and clkPar = '1') then
      for i in 0 to kWidthSRBit-1 loop
        if(i < kWidthSRBit/2) then
          sr_ref(kWidthSRBit-1-i)  <= '0';
        elsif(i = kWidthSRBit/2) then
          sr_ref(kWidthSRBit-1-i)  <= '1';
        else
          sr_ref(kWidthSRBit-1-i)  <= '0';
        end if;
      end loop;
    end if;
  end process;
    
  -- Channel buffer ---------------------------------------------------------
  --empty_all_chfifo   <= '1' when(and_reduce(empty_fifo) = '1') else '0';
  
  u_buf_sr2chfifo : process(clkPar, rst)
  begin
    if(rst = '1') then
      for i in 0 to kNumMiku-1 loop
        bufd_sr2chfifo(i)   <= (others => '0');
        bufwe_sr2chfifo(i)  <= '0';
      end loop;
    elsif(clkPar'event and clkPar = '1') then
      for i in 0 to kNumMiku-1 loop
        if(reg_sr(kNumRefPort) = sr_ref and pgfull_fifo(i) = '0') then
          bufd_sr2chfifo(i)   <= reg_sr(i);
          --bufwe_sr2chfifo(i)  <= '1';
        --else
          --bufwe_sr2chfifo(i)  <= '0';
        end if;
      end loop;
    end if;
  end process;
  
  u_we_req_detect : process(clkPar)
  begin
    if(clkPar'event and clkPar = '1') then
      shift_reg      <= shift_reg(0) & write_req;
      if(shift_reg = "01") then
        we_flag      <= '1';
      else
        we_flag      <= '0';
      end if;
    end if;
  end process;
  
  gen_chfifo : for i in 0 to kNumMiku-1 generate
    din_chfifo(i)    <= bufd_sr2chfifo(i);
    --we_chfifo(i)     <= bufwe_sr2chfifo(i) and empty_all_chfifo;
    we_chfifo(i)     <= we_flag;
    
    u_chfifo : channel_buffer_sr
      port map(
        rst        => rst,
        wr_clk     => clkPar,
        rd_clk     => clkSys,
        din        => din_chfifo(i),
        wr_en      => we_chfifo(i),
        rd_en      => re_chfifo(i),
        dout       => dout_chfifo(i),
        full       => full_fifo(i),
        empty      => empty_fifo(i),
        valid      => rv_raw_chfifo(i),
        prog_full  => pgfull_fifo(i)
        );
  end generate;
  
  -- Build one event in this block ------------------------------------------
  empty_flag     <= '0' when(unsigned(empty_fifo) = 0) else '1';
  dready_fifo    <= not empty_flag;
  
  u_re_pulse : process(clkSys, rst)
    variable    count     : integer range 0 to 8;
  begin
    if(rst = '1') then
      re_chfifo            <= (others => '0');
    elsif(clkSys'event and clkSys = '1') then
      for i in 0 to kNumMiku-1 loop
        if(rd_req(i) = '1' and count = 0) then
          re_chfifo(i)     <= '1';
          count            := count + 1;
        elsif(count = 1) then
          re_chfifo(i)     <= '0';
          count            := 0;
        else
          re_chfifo(i)     <= '0';
        end if;
      end loop;
    end if;
  end process;
  
  u_rd_chfifo : process(clkSys, rst)
  begin
    if(rst = '1') then
      reg_pulse_pos         <= (others => (others => '0'));
    elsif(clkSys'event and clkSys = '1') then
      for i in 0 to kNumMiku-1 loop
        if(rv_raw_chfifo(i) = '1') then
          reg_pulse_pos(i)  <= dout_chfifo(i);
        end if;
      end loop;
    end if;
  end process;
  
  -- Local bus process ------------------------------------------------------
  u_BusProcess : process(clkSys, rst)
  begin
    if(rst = '1') then
      dataLocalBusOut     <= x"00";
      readyLocalBus       <= '0';
      ch_sel              <= (others => '0');
      delay_array         <= (others => (others => '0'));
      width_array         <= (others => (others => '0'));
      write_req           <= '0';
      rd_req              <= (others => '0');
      state_lbus          <= Init;
    elsif(clkSys'event and clkSys = '1') then
      case state_lbus is
        when Init =>
          state_lbus      <= Idle;
          
        when Idle =>
          readyLocalBus   <= '0';
          if(weLocalBus = '1' or reLocalBus = '1') then
            state_lbus    <= Connect;
          end if;
          
        when Connect =>
          if(weLocalBus = '1') then
            state_lbus    <= Write;
          else
            state_lbus    <= Read;
          end if;
          
        when Write =>
          case addrLocalBus(kNonMultiByte'range) is
            when kChSelection(kNonMultiByte'range) =>
              ch_sel  <= dataLocalBusIn(kNumChBit-1 downto 0);
              
            when kSetDelay(kNonMultiByte'range) =>
              delay_array(to_integer(unsigned(ch_sel)))   <= dataLocalBusIn(kDelayBit-1 downto 0);
              
            when kSetPulseWidth(kNonMultiByte'range) =>
              width_array(to_integer(unsigned(ch_sel)))   <= dataLocalBusIn(kPulseWidthBit-1 downto 0);
            
            when kWriteRequest(kNonMultiByte'range) =>
              write_req                                   <= dataLocalBusIn(kWrReqBit-1);
            
            when kReadRequest(kNonMultiByte'range) =>
              rd_req(to_integer(unsigned(ch_sel)))        <= dataLocalBusIn(kRdReqBit-1);
                     
            when others => null;
          end case;
          state_lbus           <= Done;
          
        when Read =>
          case addrLocalBus(kNonMultiByte'range) is
            when kChSelection(kNonMultiByte'range) =>
              dataLocalBusOut  <= "0000" & ch_sel;
              
            when kSetDelay(kNonMultiByte'range) =>
              dataLocalBusOut  <= "0000" & delay_array(to_integer(unsigned(ch_sel)))(kDelayBit-1 downto 0);
              
            when kSetPulseWidth(kNonMultiByte'range) =>
              dataLocalBusOut  <= "0000" &width_array(to_integer(unsigned(ch_sel)))(kPulseWidthBit-1 downto 0);
              
            when kRdRegSR(kNonMultiByte'range) =>
              if(addrLocalBus(kMultiByte'range) = k1stbyte) then
                dataLocalBusOut <= reg_pulse_pos(to_integer(unsigned(ch_sel)))(7 downto 0);
              elsif(addrLocalBus(kMultiByte'range) = k2ndbyte) then
                dataLocalBusOut <= reg_pulse_pos(to_integer(unsigned(ch_sel)))(15 downto 8);
              elsif(addrLocalBus(kMultiByte'range) = k3rdbyte) then
                dataLocalBusOut <= reg_pulse_pos(to_integer(unsigned(ch_sel)))(23 downto 16);
              elsif(addrLocalBus(kMultiByte'range) = k4thbyte) then
                dataLocalBusOut <= reg_pulse_pos(to_integer(unsigned(ch_sel)))(31 downto 24);
              end if;
          
            when others =>
              dataLocalBusOut  <= x"ff";
          end case;
          state_lbus           <= Done;
          
        when Done =>
          readyLocalBus    <= '1';
          if(weLocalBus = '0' or reLocalBus = '0') then
            state_lbus     <= Idle;
          end if;
          
          rd_req           <= (others => '0');
          
        -- probably this is error --
        when others =>
          state_lbus       <= Init;
      end case;
    end if;
  end process u_BusProcess;

end RTL;