library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_framer_boundary is
end tb_framer_boundary;

architecture sim of tb_framer_boundary is

    signal clk                 : std_logic := '0';
    signal reset               : std_logic := '1';
    signal s_axis_tdata        : std_logic_vector(63 downto 0) := (others => '0');
    signal s_axis_tvalid       : std_logic := '0';
    signal s_axis_tlast        : std_logic := '0';
    signal s_axis_tready       : std_logic;
    signal downstream_ready    : std_logic := '1';
    signal parsing_done        : std_logic := '0';
    signal stream_drop         : std_logic := '0';
    signal meta_mold_msg_count : std_logic_vector(15 downto 0) := x"0002";
    signal msg_valid           : std_logic;
    signal msg_start_offset    : std_logic_vector(2 downto 0);
    signal msg_length          : std_logic_vector(15 downto 0);
    signal framer_active       : std_logic;
    signal msg_count_reg_port  : std_logic_vector(15 downto 0);

    constant CLK_PERIOD : time := 10 ns;

    type slv64_array is array (natural range <>) of std_logic_vector(63 downto 0);

    -- Two Add Orders (36 bytes each), same as toplayer_tb PKT.
    -- Word 0 has the parsing_done pulse on the same cycle.
    --
    -- msg1: length prefix at PKT(0)[63:48] = 0x0024, starts at byte 2
    -- msg2: length prefix at PKT(4)[15:0]  = 0x0024, starts at byte 0 of PKT(5)
    --       -> scenario6 path requires length_start_offset="110" when
    --          the counter fires at PKT(4)
    --
    -- With length_start_offset initialised to "000", case "000" fires
    -- instead at PKT(5) reading PKT(5)[63:48]=0x4100 as a garbage length.
    constant PKT : slv64_array(0 to 9) := (
        0 => x"0024410001000000",
        1 => x"0000000000000000",
        2 => x"0000000001420000",
        3 => x"03E84141504C2020",
        4 => x"2020000186A00024",
        5 => x"4100020000000000",
        6 => x"0000000000000000",
        7 => x"00000253000001F4",
        8 => x"4D53465420202020",
        9 => x"000F424000000000"
    );

begin

    uut : entity work.message_framer
    port map(
        clk                 => clk,
        reset               => reset,
        s_axis_tdata        => s_axis_tdata,
        s_axis_tvalid       => s_axis_tvalid,
        s_axis_tlast        => s_axis_tlast,
        s_axis_tready       => s_axis_tready,
        downstream_ready    => downstream_ready,
        parsing_done        => parsing_done,
        stream_drop         => stream_drop,
        meta_mold_msg_count => meta_mold_msg_count,
        msg_valid           => msg_valid,
        msg_start_offset    => msg_start_offset,
        msg_length          => msg_length,
        msg_count_reg_port  => msg_count_reg_port,
        framer_active       => framer_active
    );

    clk <= not clk after CLK_PERIOD / 2;

    stim_proc : process
    begin
        reset <= '1';
        wait for CLK_PERIOD * 4;
        reset <= '0';
        wait until falling_edge(clk);

        -- ----------------------------------------------------------------
        -- Drive two back-to-back Add Orders.
        -- parsing_done pulses on the same cycle as PKT(0).
        -- Watch msg_valid, msg_start_offset, msg_length carefully:
        --
        --   Expected if scenario6 fires correctly:
        --     PKT(0): msg_valid=1, offset="010", length=0x0024
        --     PKT(5): msg_valid=1, offset="000", length=0x0024
        --
        --   Actual with length_start_offset="000" bug:
        --     PKT(0): msg_valid=1, offset="010", length=0x0024
        --     PKT(5): msg_valid=1, offset="010", length=0x4100 (garbage)
        -- ----------------------------------------------------------------
        report "=== boundary test: two Add Orders ===" severity note;

        s_axis_tvalid <= '1';

        s_axis_tdata <= PKT(0);
        parsing_done <= '1';
        wait for CLK_PERIOD;
        parsing_done <= '0';

        for i in 1 to 8 loop
            s_axis_tdata <= PKT(i);
            wait for CLK_PERIOD;
        end loop;

        s_axis_tdata <= PKT(9);
        s_axis_tlast <= '1';
        wait for CLK_PERIOD;

        s_axis_tvalid <= '0';
        s_axis_tlast  <= '0';
        s_axis_tdata  <= (others => '0');
        wait for CLK_PERIOD * 5;

        report "=== done ===" severity note;
        wait;
    end process;

end sim;
