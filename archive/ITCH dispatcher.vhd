library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity itch_dispatcher is
port(
    clk              : in  std_logic;
    reset            : in  std_logic;

    -------------------------------------------------------
    -- Raw stream
    -------------------------------------------------------
    s_axis_tdata     : in  std_logic_vector(63 downto 0);
    s_axis_tvalid    : in  std_logic;
    s_axis_tlast     : in  std_logic;
    s_axis_tready    : out std_logic;
    downstream_ready : in  std_logic;

    -------------------------------------------------------
    -- From framer
    -------------------------------------------------------
    msg_valid        : in  std_logic;
    msg_start_offset : in  std_logic_vector(2 downto 0);
    msg_length       : in  std_logic_vector(15 downto 0);

    -------------------------------------------------------
    -- To extractors
    -------------------------------------------------------
    add_order_en     : out std_logic;
    delete_order_en  : out std_logic;
    cancel_order_en  : out std_logic;
    replace_order_en : out std_logic;
    exec_order_en    : out std_logic;

    -- forwarded to all extractors
    out_msg_start_offset : out std_logic_vector(2 downto 0);
    out_msg_length       : out std_logic_vector(15 downto 0)
);
end itch_dispatcher;

architecture BHVitchdispatcher of itch_dispatcher is

signal type_byte : std_logic_vector(7 downto 0) := (others => '0');

begin

process(clk)
begin
    if rising_edge(clk) then
        if reset = '1' or s_axis_tlast = '1' then
            add_order_en     <= '0';
            delete_order_en  <= '0';
            cancel_order_en  <= '0';
            replace_order_en <= '0';
            exec_order_en    <= '0';

        elsif s_axis_tvalid = '1' and downstream_ready = '1' then

            add_order_en     <= '0';
            delete_order_en  <= '0';
            cancel_order_en  <= '0';
            replace_order_en <= '0';
            exec_order_en    <= '0';

            if msg_valid = '1' then

                type_byte <= s_axis_tdata(63 - to_integer(unsigned(msg_start_offset)) * 8
                             downto 56 - to_integer(unsigned(msg_start_offset)) * 8);

                out_msg_start_offset <= msg_start_offset;
                out_msg_length       <= msg_length;

                case s_axis_tdata(63 - to_integer(unsigned(msg_start_offset)) * 8
                                  downto 56 - to_integer(unsigned(msg_start_offset)) * 8) is
                    when x"41" => add_order_en     <= '1'; -- 'A'
                    when x"46" => add_order_en     <= '1'; -- 'F' Add Order + MPID
                    when x"45" => exec_order_en    <= '1'; -- 'E'
                    when x"43" => exec_order_en    <= '1'; -- 'C' Exec with price
                    when x"44" => delete_order_en  <= '1'; -- 'D'
                    when x"58" => cancel_order_en  <= '1'; -- 'X'
                    when x"55" => replace_order_en <= '1'; -- 'U'
                    when others => null;                   -- discard
                end case;

            end if;
        end if;
    end if;
end process;

s_axis_tready <= downstream_ready;

end BHVitchdispatcher;