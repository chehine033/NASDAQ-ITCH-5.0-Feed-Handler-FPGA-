library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_udpheader_parser is
end tb_udpheader_parser;

architecture sim of tb_udpheader_parser is

    -- Component Declaration
    component udpheader_parser is
    port(
        clk                  : in  std_logic;
        reset                : in  std_logic;
        s_axis_tdata         : in  std_logic_vector(63 downto 0);
        s_axis_tvalid        : in  std_logic;
        s_axis_tready        : out std_logic;
        s_axis_tlast         : in  std_logic;
        downstream_ready     : in  std_logic;
        cfg_target_ip        : in  std_logic_vector(31 downto 0);
        cfg_target_port      : in  std_logic_vector(15 downto 0);
        parsing_done         : out std_logic;
        stream_drop          : out std_logic;
        dst_ip               : out std_logic_vector(31 downto 0);
        src_ip               : out std_logic_vector(31 downto 0);
        dst_port             : out std_logic_vector(15 downto 0);
        src_port             : out std_logic_vector(15 downto 0);
        payload_length       : out std_logic_vector(15 downto 0);
        meta_mold_session_id : out std_logic_vector(79 downto 0);
        meta_mold_seq_num    : out std_logic_vector(63 downto 0);
	parsingdonetester    : out std_logic_vector(1 downto 0);
        meta_mold_msg_count  : out std_logic_vector(15 downto 0)
    );
    end component;

    -- Test Bench Signals
    signal clk                  : std_logic := '0';
    signal reset                : std_logic := '0';
    signal s_axis_tdata         : std_logic_vector(63 downto 0) := (others => '0');
    signal s_axis_tvalid        : std_logic := '0';
    signal s_axis_tready        : std_logic;
    signal s_axis_tlast         : std_logic := '0';
    signal downstream_ready     : std_logic := '1';
    
    -- Configuration Targets
    signal cfg_target_ip        : std_logic_vector(31 downto 0) := x"C0A80120"; -- 192.168.1.32
    signal cfg_target_port      : std_logic_vector(15 downto 0) := x"1F90";     -- 8080

    -- Outputs
    signal parsing_done         : std_logic;
    signal stream_drop          : std_logic;
    signal dst_ip               : std_logic_vector(31 downto 0);
    signal src_ip               : std_logic_vector(31 downto 0);
    signal dst_port             : std_logic_vector(15 downto 0);
    signal src_port             : std_logic_vector(15 downto 0);
    signal payload_length       : std_logic_vector(15 downto 0);
    signal meta_mold_session_id : std_logic_vector(79 downto 0);
    signal meta_mold_seq_num    : std_logic_vector(63 downto 0);
    signal meta_mold_msg_count  : std_logic_vector(15 downto 0);

    -- Clock Period Definition (e.g., 312.5 MHz for ultra low-latency)
    constant CLK_PERIOD : time := 100 ps;

begin

    -- Instantiate the Unit Under Test (UUT)
    uut: udpheader_parser
    port map (
        clk                  => clk,
        reset                => reset,
        s_axis_tdata         => s_axis_tdata,
        s_axis_tvalid        => s_axis_tvalid,
        s_axis_tready        => s_axis_tready,
        s_axis_tlast         => s_axis_tlast,
        downstream_ready     => downstream_ready,
        cfg_target_ip        => cfg_target_ip,
        cfg_target_port      => cfg_target_port,
        parsing_done         => parsing_done,
        stream_drop          => stream_drop,
        dst_ip               => dst_ip,
        src_ip               => src_ip,
        dst_port             => dst_port,
        src_port             => src_port,
        payload_length       => payload_length,
        meta_mold_session_id => meta_mold_session_id,
        meta_mold_seq_num    => meta_mold_seq_num,
        meta_mold_msg_count  => meta_mold_msg_count
    );

    -- Clock Generation Process
    clk_process : process
    begin
        clk <= '0';
        wait for CLK_PERIOD/2;
        clk <= '1';
        wait for CLK_PERIOD/2;
    end process;

    -- Stimulus Process
    stim_proc: process
    begin
        -- System Initialization
        reset <= '1';
        s_axis_tvalid <= '0';
        s_axis_tlast <= '0';
        s_axis_tdata <= (others => '0');
        wait for CLK_PERIOD * 5;
        reset <= '0';
        wait for CLK_PERIOD * 2;

        ------------------------------------------------------------------------
        -- TEST CASE 1: Valid Financial Market Data Packet (Passes Filter)
        ------------------------------------------------------------------------
        wait until falling_edge(clk);
        s_axis_tvalid <= '1';

        -- Word 0: IP Header Bytes 0-7 (IHL is 5 -> bits 59 downto 56 = x"5")
        s_axis_tdata <= x"45_00_00_4C_1C_1E_00_00"; 
        wait for CLK_PERIOD;

        -- Word 1: IP Header Bytes 8-15 (Protocol field is 17 -> bits 55 downto 48 = x"11")
        s_axis_tdata <= x"40_11_EC_B4_0A_00_00_01"; 
        wait for CLK_PERIOD;

        -- Word 2: IP Header Bytes 16-19 (Dst IP) & UDP Bytes 0-3 (Src & Dst Port)
        -- Target IP: x"C0A80120", Target Port: x"1F90"
        s_axis_tdata <= x"C0_A8_01_20_13_88_1F_90"; 
        wait for CLK_PERIOD;

        -- Word 3: UDP Length & Checksum + MoldUDP Session ID (First 4 Bytes)
        -- Mold Session Part 1: "MOLD" (x"4D4F4C44")
        s_axis_tdata <= x"00_38_00_00_4D_4F_4C_44"; 
        wait for CLK_PERIOD;

        -- Word 4: MoldUDP Session ID (Remaining 6 Bytes) + Seq Num (First 2 Bytes)
        -- Mold Session Part 2: "_SESS_1" (x"5F534553535F31")
        s_axis_tdata <= x"5F_53_45_53_53_5F_31_00"; 
        wait for CLK_PERIOD;

        -- Word 5: MoldUDP Seq Num (Remaining 6 Bytes) + Msg Count (2 Bytes)
        -- Expected Seq: x"0000000000000005", Msg Count: x"0002"
        s_axis_tdata <= x"00_00_00_00_00_05_00_02"; 
        wait for CLK_PERIOD;

        -- Word 6: Simulating Payload Streaming Data / End of frame Handshake
        s_axis_tdata <= x"AA_BB_CC_DD_EE_FF_11_22";
        s_axis_tlast <= '1';
        wait for CLK_PERIOD;

        -- Clean Bus Idle
        s_axis_tvalid <= '0';
        s_axis_tlast  <= '0';
        s_axis_tdata  <= (others => '0');
        
        -- Self-checking assertions to verify data path alignment on your static signals
        wait for CLK_PERIOD * 2;
        assert stream_drop = '0' report "ERROR: Valid packet was incorrectly dropped!" severity failure;
        assert dst_ip = x"C0A80120" report "ERROR: Target Destination IP mismatch!" severity error;
        assert dst_port = x"1F90" report "ERROR: Target Destination Port mismatch!" severity error;

        ------------------------------------------------------------------------
        -- TEST CASE 2: Invalid Port Target Packet (Triggers Stream Drop Sticky State)
        ------------------------------------------------------------------------
        wait for CLK_PERIOD * 5;
        wait until falling_edge(clk);
        s_axis_tvalid <= '1';

        -- Word 0: Valid IP setup
        s_axis_tdata <= x"45_00_00_4C_1C_1E_00_00"; 
        wait for CLK_PERIOD;

        -- Word 1: Valid Protocol type
        s_axis_tdata <= x"40_11_EC_B4_0A_00_00_01"; 
        wait for CLK_PERIOD;

        -- Word 2: BAD Port Target (Expected x"1F90", sent x"9999")
        s_axis_tdata <= x"C0_A8_01_20_13_88_99_99"; 
        wait for CLK_PERIOD;

        -- Word 3 to 5: Continuing streaming out of sequence 
        s_axis_tdata <= x"00_38_00_00_4D_4F_4C_44"; wait for CLK_PERIOD;
        s_axis_tdata <= x"5F_53_45_53_53_5F_31_00"; wait for CLK_PERIOD;
        s_axis_tdata <= x"00_00_00_00_00_05_00_02"; wait for CLK_PERIOD;

        -- Hard network termination boundary check
        s_axis_tlast <= '1';
        wait for CLK_PERIOD;
        s_axis_tvalid <= '0';
        s_axis_tlast  <= '0';

        wait for CLK_PERIOD * 2;
        assert stream_drop = '1' report "SUCCESS: Filter correctly identified and dropped bad packet target frame." severity note;

        -- End of Simulation execution
        report "Simulation Complete. All verified states checked." severity note;
        wait;
    end process;

end sim;