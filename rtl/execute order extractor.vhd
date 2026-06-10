library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity ExecuteOrderExtractor is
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
    execute_order_en     : in  std_logic;
    execute_order_valid  : out std_logic;
    order_ref            : out std_logic_vector(63 downto 0);
    executed_shares      : out std_logic_vector(31 downto 0);
    match_number         : out std_logic_vector(63 downto 0);
    locate               : out std_logic_vector(15 downto 0)
);
end ExecuteOrderExtractor;

architecture BHVExecuteOrderExtractor of ExecuteOrderExtractor is

    -- Order Executed: 31 bytes. Max offset 7 -> 7+31=38 bytes -> 5 words = 320 bits.
    signal ExeOrderContainer : std_logic_vector(319 downto 0) := (others => '0');
    signal cyclenum          : std_logic_vector(2 downto 0)   := "111";
    signal cyclecounter      : std_logic_vector(2 downto 0)   := (others => '0');
    signal offset_saver      : std_logic_vector(2 downto 0)   := (others => '0');
    signal tlast_r           : std_logic                       := '0';

    -- Combinational view of container after shifting in current tdata.
    -- Read on final cycle so back-to-back messages cannot corrupt output.
    signal shifted : std_logic_vector(319 downto 0);

    -- Container fills bottom-up. After 5 shifts word 0 sits at (319:256).
    -- base = 319 - offset_saver*8
    --
    -- ITCH Order Executed fields (from message byte 0):
    --   bytes 1-2  : locate
    --   bytes 11-18: order_ref
    --   bytes 19-22: executed_shares
    --   bytes 23-30: match_number
    --
    -- cyclenum: offsets 0-1 -> "100", offsets 2-7 -> "101"

begin

    s_axis_tready <= downstream_ready;
    shifted       <= ExeOrderContainer(255 downto 0) & s_axis_tdata;

    process(clk)
    begin
        if rising_edge(clk) then

            tlast_r             <= s_axis_tlast;
            execute_order_valid <= '0';

            if reset = '1' then
                cyclecounter      <= (others => '0');
                cyclenum          <= "111";
                ExeOrderContainer <= (others => '0');

            elsif (s_axis_tvalid = '1' or tlast_r = '1') and downstream_ready = '1' and cyclecounter = cyclenum then
                    -- Decode immediately from the fully-shifted container. Runs
                    -- even if tlast_r='1' so a message completing on the same
                    -- cycle the packet ends isn't dropped by the tlast reset below.
                    ExeOrderContainer   <= shifted;
                    execute_order_valid <= '1';

                    case offset_saver is
                        -- locate         = base-8  downto base-23
                        -- order_ref      = base-88 downto base-151
                        -- executed_shares= base-152 downto base-183
                        -- match_number   = base-184 downto base-247
                        when "000" => -- base=319
                            locate          <= shifted(311 downto 296);
                            order_ref       <= shifted(231 downto 168);
                            executed_shares <= shifted(167 downto 136);
                            match_number    <= shifted(135 downto  72);
                        when "001" => -- base=311
                            locate          <= shifted(303 downto 288);
                            order_ref       <= shifted(223 downto 160);
                            executed_shares <= shifted(159 downto 128);
                            match_number    <= shifted(127 downto  64);
                        when "010" => -- base=303
                            locate          <= shifted(295 downto 280);
                            order_ref       <= shifted(215 downto 152);
                            executed_shares <= shifted(151 downto 120);
                            match_number    <= shifted(119 downto  56);
                        when "011" => -- base=295
                            locate          <= shifted(287 downto 272);
                            order_ref       <= shifted(207 downto 144);
                            executed_shares <= shifted(143 downto 112);
                            match_number    <= shifted(111 downto  48);
                        when "100" => -- base=287
                            locate          <= shifted(279 downto 264);
                            order_ref       <= shifted(199 downto 136);
                            executed_shares <= shifted(135 downto 104);
                            match_number    <= shifted(103 downto  40);
                        when "101" => -- base=279
                            locate          <= shifted(271 downto 256);
                            order_ref       <= shifted(191 downto 128);
                            executed_shares <= shifted(127 downto  96);
                            match_number    <= shifted( 95 downto  32);
                        when "110" => -- base=271
                            locate          <= shifted(263 downto 248);
                            order_ref       <= shifted(183 downto 120);
                            executed_shares <= shifted(119 downto  88);
                            match_number    <= shifted( 87 downto  24);
                        when "111" => -- base=263
                            locate          <= shifted(255 downto 240);
                            order_ref       <= shifted(175 downto 112);
                            executed_shares <= shifted(111 downto  80);
                            match_number    <= shifted( 79 downto  16);
                        when others => null;
                    end case;

                    cyclecounter <= "000";

                    if tlast_r = '1' then
                        cyclenum          <= "111";
                        ExeOrderContainer <= (others => '0');
                    elsif execute_order_en = '1' then
                        offset_saver <= msg_start_offset;
                        cyclecounter <= "001";
                        case msg_start_offset is
                            when "000"|"001" => cyclenum <= "100";
                            when others      => cyclenum <= "101";
                        end case;
                    end if;

            elsif tlast_r = '1' then
                cyclecounter      <= (others => '0');
                cyclenum          <= "111";
                ExeOrderContainer <= (others => '0');

            elsif s_axis_tvalid = '1' and downstream_ready = '1' then

                if execute_order_en = '1' and cyclecounter = "000" then
                    offset_saver <= msg_start_offset;
                    cyclecounter <= "001";
                    case msg_start_offset is
                        when "000"|"001" => cyclenum <= "100";
                        when others      => cyclenum <= "101";
                    end case;
                    ExeOrderContainer(319 downto 64) <= ExeOrderContainer(255 downto 0);
                    ExeOrderContainer(63  downto  0) <= s_axis_tdata;

                elsif cyclecounter /= "000" and cyclecounter /= cyclenum then
                    cyclecounter <= std_logic_vector(unsigned(cyclecounter) + 1);
                    ExeOrderContainer(319 downto 64) <= ExeOrderContainer(255 downto 0);
                    ExeOrderContainer(63  downto  0) <= s_axis_tdata;

                end if;
            end if;
        end if;
    end process;

end BHVExecuteOrderExtractor;
