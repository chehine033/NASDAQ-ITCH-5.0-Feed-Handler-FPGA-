library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity CancelOrderExtractor is
port (
    clk                  : in  std_logic;
    reset                : in  std_logic;
    s_axis_tdata         : in  std_logic_vector(63 downto 0);
    s_axis_tvalid        : in  std_logic;
    s_axis_tlast         : in  std_logic;
    s_axis_tready        : out std_logic;
    downstream_ready     : in  std_logic;
    msg_valid            : in  std_logic;
    msg_start_offset     : in  std_logic_vector(2 downto 0);
    cancel_order_en      : in  std_logic;
    cancel_order_valid   : out std_logic;
    order_ref            : out std_logic_vector(63 downto 0);
    cancelled_shares     : out std_logic_vector(31 downto 0);
    locate               : out std_logic_vector(15 downto 0)
);
end CancelOrderExtractor;

architecture BHVCancelOrderExtractor of CancelOrderExtractor is

    -- Cancel Order: 23 bytes. Max offset 7 -> 7+23=30 bytes -> 4 words = 256 bits.
    signal CanOrderContainer : std_logic_vector(255 downto 0) := (others => '0');
    signal cyclenum          : std_logic_vector(2 downto 0)   := "111";
    signal cyclecounter      : std_logic_vector(2 downto 0)   := (others => '0');
    signal offset_saver      : std_logic_vector(2 downto 0)   := (others => '0');
    signal tlast_r           : std_logic                       := '0';

    -- Combinational view of container after shifting in current tdata.
    -- Read on final cycle so back-to-back messages cannot corrupt output.
    signal shifted : std_logic_vector(255 downto 0);

    -- Container fills bottom-up. After 4 shifts word 0 sits at (255:192).
    -- base = 255 - offset_saver*8
    --
    -- ITCH Cancel Order fields (from message byte 0):
    --   bytes 1-2  : locate
    --   bytes 11-18: order_ref
    --   bytes 19-22: cancelled_shares
    --
    -- cyclenum: offsets 0-1 -> "011", offsets 2-7 -> "100"

begin

    s_axis_tready <= downstream_ready;
    shifted       <= CanOrderContainer(191 downto 0) & s_axis_tdata;

    process(clk)
    begin
        if rising_edge(clk) then

            tlast_r            <= s_axis_tlast;
            cancel_order_valid <= '0';

            if reset = '1' then
                cyclecounter      <= (others => '0');
                cyclenum          <= "111";
                CanOrderContainer <= (others => '0');

            elsif (s_axis_tvalid = '1' or tlast_r = '1') and downstream_ready = '1' and cyclecounter = cyclenum then
                    -- Decode immediately from the fully-shifted container. Runs
                    -- even if tlast_r='1' so a message completing on the same
                    -- cycle the packet ends isn't dropped by the tlast reset below.
                    CanOrderContainer  <= shifted;
                    cancel_order_valid <= '1';

                    case offset_saver is
                        when "000" => -- base=255
                            locate           <= shifted(247 downto 232);
                            order_ref        <= shifted(167 downto 104);
                            cancelled_shares <= shifted(103 downto  72);
                        when "001" => -- base=247
                            locate           <= shifted(239 downto 224);
                            order_ref        <= shifted(159 downto  96);
                            cancelled_shares <= shifted( 95 downto  64);
                        when "010" => -- base=239
                            locate           <= shifted(231 downto 216);
                            order_ref        <= shifted(151 downto  88);
                            cancelled_shares <= shifted( 87 downto  56);
                        when "011" => -- base=231
                            locate           <= shifted(223 downto 208);
                            order_ref        <= shifted(143 downto  80);
                            cancelled_shares <= shifted( 79 downto  48);
                        when "100" => -- base=223
                            locate           <= shifted(215 downto 200);
                            order_ref        <= shifted(135 downto  72);
                            cancelled_shares <= shifted( 71 downto  40);
                        when "101" => -- base=215
                            locate           <= shifted(207 downto 192);
                            order_ref        <= shifted(127 downto  64);
                            cancelled_shares <= shifted( 63 downto  32);
                        when "110" => -- base=207
                            locate           <= shifted(199 downto 184);
                            order_ref        <= shifted(119 downto  56);
                            cancelled_shares <= shifted( 55 downto  24);
                        when "111" => -- base=199
                            locate           <= shifted(191 downto 176);
                            order_ref        <= shifted(111 downto  48);
                            cancelled_shares <= shifted( 47 downto  16);
                        when others => null;
                    end case;

                    cyclecounter <= "000";

                    if tlast_r = '1' then
                        cyclenum          <= "111";
                        CanOrderContainer <= (others => '0');
                    elsif cancel_order_en = '1' then
                        offset_saver <= msg_start_offset;
                        cyclecounter <= "001";
                        case msg_start_offset is
                            when "000"|"001" => cyclenum <= "011";
                            when others      => cyclenum <= "100";
                        end case;
                    end if;

            elsif tlast_r = '1' then
                cyclecounter      <= (others => '0');
                cyclenum          <= "111";
                CanOrderContainer <= (others => '0');

            elsif s_axis_tvalid = '1' and downstream_ready = '1' then

                if cancel_order_en = '1' and cyclecounter = "000" then
                    offset_saver <= msg_start_offset;
                    cyclecounter <= "001";
                    case msg_start_offset is
                        when "000"|"001" => cyclenum <= "011";
                        when others      => cyclenum <= "100";
                    end case;
                    CanOrderContainer(255 downto 64) <= CanOrderContainer(191 downto 0);
                    CanOrderContainer(63  downto  0) <= s_axis_tdata;

                elsif cyclecounter /= "000" and cyclecounter /= cyclenum then
                    cyclecounter <= std_logic_vector(unsigned(cyclecounter) + 1);
                    CanOrderContainer(255 downto 64) <= CanOrderContainer(191 downto 0);
                    CanOrderContainer(63  downto  0) <= s_axis_tdata;

                end if;
            end if;
        end if;
    end process;

end BHVCancelOrderExtractor;
