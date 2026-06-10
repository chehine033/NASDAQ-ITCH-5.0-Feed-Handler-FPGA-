library ieee;
use ieee.std_logic_1164.all;

entity udpheader_parser is
port(
    clk                  : in  std_logic;
    reset                : in  std_logic; -- Standard active-high reset
    
    ------------------------------------------------------------------------
    -- Upstream Interface (Input from Network Layer - Starts at IP Header)
    ------------------------------------------------------------------------
    s_axis_tdata         : in  std_logic_vector(63 downto 0);
    s_axis_tvalid        : in  std_logic;
    s_axis_tready        : out std_logic; -- Driven by parser and backpressure
    s_axis_tlast	 : in  std_logic; 
    ------------------------------------------------------------------------
    -- Downstream Control / Configuration (Inputs)
    ------------------------------------------------------------------------
    downstream_ready     : in  std_logic; -- Backpressure input from payload logic
    cfg_target_ip        : in  std_logic_vector(31 downto 0); 
    cfg_target_port      : in  std_logic_vector(15 downto 0);

    ------------------------------------------------------------------------
    -- Extracted Metadata Outputs 
    ------------------------------------------------------------------------
    parsing_done         : out std_logic; -- Pulses high for 1 cycle when header is parsed
    stream_drop          : out std_logic; -- High if packet fails IP/Port filter checks
    
    -- Network Layer Metadata (Optional trace fields)
    dst_ip               : out std_logic_vector(31 downto 0);
    src_ip               : out std_logic_vector(31 downto 0);
    dst_port             : out std_logic_vector(15 downto 0);
    src_port             : out std_logic_vector(15 downto 0);
    payload_length       : out std_logic_vector(15 downto 0); -- From UDP header length field
    
    -- MoldUDP64 Session Metadata (Critical for ITCH tracking)
    meta_mold_session_id : out std_logic_vector(79 downto 0); -- 10 Bytes
    meta_mold_seq_num    : out std_logic_vector(63 downto 0); -- 8 Bytes
    meta_mold_msg_count  : out std_logic_vector(15 downto 0) -- 2 Bytes

);
end udpheader_parser;

architecture BHVudpheader_parser of udpheader_parser is 

    signal TBContainer        : std_logic_vector(383 downto 0) := (others => '0');
    signal validcyclescounter : std_logic_vector(5 downto 0)   := (others => '0');
    signal filter             : std_logic := '0';
    signal header_done        : std_logic := '0';

begin

    --------------------------------------------------------------------
    -- Main shift register + filter process
    --------------------------------------------------------------------
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' or s_axis_tlast='1' then
                TBContainer        <= (others => '0');
                validcyclescounter <= (others => '0');
                filter             <= '0';
                header_done        <= '0';

            elsif s_axis_tvalid = '1' and downstream_ready = '1' then

                if header_done = '0' then
                    if validcyclescounter(5) = '0' then
                        -- Shift register fill
                        TBContainer(63  downto 0)   <= s_axis_tdata;
                        TBContainer(127 downto 64)  <= TBContainer(63  downto 0);
                        TBContainer(191 downto 128) <= TBContainer(127 downto 64);
                        TBContainer(255 downto 192) <= TBContainer(191 downto 128);
                        TBContainer(319 downto 256) <= TBContainer(255 downto 192);
                        TBContainer(383 downto 320) <= TBContainer(319 downto 256);
                        validcyclescounter <= validcyclescounter(4 downto 0) & '1';
                        if validcyclescounter = "000000" then
                            if s_axis_tdata(59 downto 56) /= x"5" then
                                filter <= '1';
                            end if;
                        end if;
                        if validcyclescounter = "000001" then
                            if s_axis_tdata(55 downto 48) /= x"11" then
                                filter <= '1';
                            end if;
                        end if;
                        if validcyclescounter = "000011" then
                            if s_axis_tdata(63 downto 32) /= cfg_target_ip or
                               s_axis_tdata(15 downto 0)  /= cfg_target_port then
                                filter <= '1';
                            end if;
                        end if;
                    else
                        -- Header fully assembled: go quiet until tlast
                        validcyclescounter <= (others => '0');
                        header_done        <= '1';
                    end if;
                end if;

                -- Clear filter on tlast so next packet starts clean
                if s_axis_tlast = '1' then
                    filter <= '0';
                end if;

            end if;
        end if;
    end process;

    --------------------------------------------------------------------
    -- Output assignments (concurrent, from TBContainer)
    --------------------------------------------------------------------
    src_ip           <= TBContainer(287 downto 256);
    dst_ip           <= TBContainer(255 downto 224);
    src_port         <= TBContainer(223 downto 208);
    dst_port         <= TBContainer(207 downto 192);
    payload_length   <= TBContainer(191 downto 176);

    meta_mold_session_id <= TBContainer(159 downto 80);
    meta_mold_seq_num    <= TBContainer(79  downto 16);
    meta_mold_msg_count  <= TBContainer(15  downto 0);

    --------------------------------------------------------------------
    -- Control outputs
    --------------------------------------------------------------------
    s_axis_tready <= downstream_ready;
    parsing_done  <= validcyclescounter(5) and not filter;
    stream_drop   <= filter;

end architecture BHVudpheader_parser;

	
	  
	
		

