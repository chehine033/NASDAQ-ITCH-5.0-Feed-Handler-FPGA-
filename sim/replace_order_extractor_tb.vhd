library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_replace_order_extractor is
end tb_replace_order_extractor;

architecture sim of tb_replace_order_extractor is

    signal clk              : std_logic := '0';
    signal reset            : std_logic := '1';
    signal s_axis_tdata     : std_logic_vector(63 downto 0) := (others => '0');
    signal s_axis_tvalid    : std_logic := '0';
    signal s_axis_tlast     : std_logic := '0';
    signal s_axis_tready    : std_logic;
    signal downstream_ready : std_logic := '1';
    signal msg_valid        : std_logic := '0';
    signal msg_start_offset : std_logic_vector(2 downto 0) := "010";
    signal replace_order_en : std_logic := '0';

    signal replace_order_valid : std_logic;
    signal old_order_ref       : std_logic_vector(63 downto 0);
    signal new_order_ref       : std_logic_vector(63 downto 0);
    signal shares              : std_logic_vector(31 downto 0);
    signal price               : std_logic_vector(31 downto 0);

    constant CLK_PERIOD : time := 10 ns;

    type slv64_array is array (natural range <>) of std_logic_vector(63 downto 0);

    -- ---------------------------------------------------------------
    -- Replace Order: 35 bytes, msg_start_offset = "010"
    -- Type byte (0x55 'U') at W0[47:40], extractor accumulates 6 words.
    --
    -- Field values:
    --   old_order_ref = 0x0000000000000007
    --   new_order_ref = 0x0000000000000008
    --   shares        = 0x000003E8  (1000)
    --   price         = 0x000F4240  (1000000)
    --
    -- Byte layout (message starts at stream byte 2):
    --   W0: [--][--][type=0x55][locate_h=0x00][locate_l=0x05][trk_h][trk_l][ts5]
    --   W1: [ts4][ts3][ts2][ts1][ts0=0x03][old7][old6][old5]
    --   W2: [old4][old3][old2][old1][old0=0x07][new7][new6][new5]
    --   W3: [new4][new3][new2][new1][new0=0x08][shr3][shr2][shr1]
    --   W4: [shr0=0xE8][prc3=0x00][prc2=0x0F][prc1=0x42][prc0=0x40][--][--][--]
    --   W5: padding (6th shift triggers output_flag)
    -- ---------------------------------------------------------------
    constant MSG : slv64_array(0 to 5) := (
        0 => x"0055000500000000",
        1 => x"0000000003000000",
        2 => x"0000000007000000",
        3 => x"0000000008000003",
        4 => x"E8000F4240000000",
        5 => x"0000000000000000"
    );

begin

    uut : entity work.ReplaceOrderExtractor
    port map(
        clk                 => clk,
        reset               => reset,
        s_axis_tdata        => s_axis_tdata,
        s_axis_tvalid       => s_axis_tvalid,
        s_axis_tlast        => s_axis_tlast,
        s_axis_tready       => s_axis_tready,
        downstream_ready    => downstream_ready,
        msg_valid           => msg_valid,
        msg_start_offset    => msg_start_offset,
        replace_order_en    => replace_order_en,
        replace_order_valid => replace_order_valid,
        old_order_ref       => old_order_ref,
        new_order_ref       => new_order_ref,
        shares              => shares,
        price               => price
    );

    clk <= not clk after CLK_PERIOD / 2;

    stim_proc : process
    begin
        reset <= '1';
        wait for CLK_PERIOD * 4;
        reset <= '0';
        wait until falling_edge(clk);

        -- ================================================================
        -- Drive 6 words: W0 with enable pulsed, W1-W5 idle.
        -- Extractor accumulates across 6 shifts then fires output_flag.
        -- replace_order_valid fires on the next active cycle after W5.
        --
        -- Expected:
        --   replace_order_valid = '1' (single cycle)
        --   old_order_ref = 0x0000000000000007
        --   new_order_ref = 0x0000000000000008
        --   shares        = 0x000003E8
        --   price         = 0x000F4240
        -- ================================================================
        report "=== Replace Order extractor test ===" severity note;

        s_axis_tvalid <= '1';

        -- W0: pulse enable + valid so the extractor latches offset and starts
        s_axis_tdata    <= MSG(0);
        msg_valid       <= '1';
        replace_order_en <= '1';
        wait for CLK_PERIOD;
        msg_valid        <= '0';
        replace_order_en <= '0';

        -- W1 through W5: extractor accumulates silently
        for i in 1 to 5 loop
            s_axis_tdata <= MSG(i);
            wait for CLK_PERIOD;
        end loop;

        -- One extra idle cycle: output_flag fires replace_order_valid here
        s_axis_tdata <= (others => '0');
        wait for CLK_PERIOD;

        -- End of packet
        s_axis_tvalid <= '0';
        s_axis_tlast  <= '1';
        wait for CLK_PERIOD;
        s_axis_tlast  <= '0';
        wait for CLK_PERIOD * 5;

        report "=== done ===" severity note;
        wait;
    end process;

end sim;
