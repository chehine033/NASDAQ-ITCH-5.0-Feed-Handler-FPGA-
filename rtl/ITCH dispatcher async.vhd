
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity itch_dispatcher is
port(
    -------------------------------------------------------
    -- Raw stream
    -------------------------------------------------------
    s_axis_tdata     : in  std_logic_vector(63 downto 0);
    s_axis_tvalid    : in  std_logic;
    s_axis_tready    : out std_logic;
    downstream_ready : in  std_logic;

    -------------------------------------------------------
    -- From framer
    -------------------------------------------------------
    msg_valid        : in  std_logic;
    msg_start_offset : in  std_logic_vector(2 downto 0);

    -------------------------------------------------------
    -- To extractors
    -------------------------------------------------------
    add_order_en     : out std_logic;
    delete_order_en  : out std_logic;
    cancel_order_en  : out std_logic;
    replace_order_en : out std_logic;
    exec_order_en    : out std_logic
);
end itch_dispatcher;

architecture BHVitchdispatcher of itch_dispatcher is

signal type_byte : std_logic_vector(7 downto 0);

begin

type_byte <= s_axis_tdata(63 - to_integer(unsigned(msg_start_offset)) * 8
                          downto 56 - to_integer(unsigned(msg_start_offset)) * 8);

add_order_en     <= '1' when msg_valid = '1' and s_axis_tvalid = '1' and downstream_ready = '1'
                        and (type_byte = x"41" or type_byte = x"46") else '0';

delete_order_en  <= '1' when msg_valid = '1' and s_axis_tvalid = '1' and downstream_ready = '1'
                        and type_byte = x"44" else '0';

cancel_order_en  <= '1' when msg_valid = '1' and s_axis_tvalid = '1' and downstream_ready = '1'
                        and type_byte = x"58" else '0';

replace_order_en <= '1' when msg_valid = '1' and s_axis_tvalid = '1' and downstream_ready = '1'
                        and type_byte = x"55" else '0';

exec_order_en    <= '1' when msg_valid = '1' and s_axis_tvalid = '1' and downstream_ready = '1'
                        and (type_byte = x"45" or type_byte = x"43") else '0';

s_axis_tready    <= downstream_ready;

end BHVitchdispatcher;