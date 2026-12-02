"""One set of listing fixtures exercises the pack builder and the live scanner's formula."""
import os
import subprocess
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import prices


class MarketPriceTest(unittest.TestCase):
    def test_live_and_pack_agree(self):
        lua = """
local addon = dofile("tools/tests/addon.lua")
addon.load("History")
local flat, qty = {}, 0
for price, count in io.read("*a"):gmatch("(%d+) (%d+)") do
  flat[#flat + 1] = math.floor(tonumber(price) / tonumber(count) + 0.5)
  flat[#flat + 1] = tonumber(count)
  qty = qty + tonumber(count)
end
print(addon.History.MarketPrice(flat, qty))
"""
        # Rows are sorted by unit price, as they are before Scanner calls MarketPrice.
        for rows, expected in [
            ([(1000000, 100), (5000000000, 10000)], 10000),
            ([(100, 1), (15000, 100)], 147),  # exactly 1.5 times is included
            ([(100, 1), (15100, 100)], 100),
            ([(5, 2), (400, 100)], 4),  # round the unit price before testing the jump
            ([(30, 10)], 3),
            ([(50, 5), (55, 5), (1200, 100)], 11),  # take a partial final stack
        ]:
            with self.subTest(rows=rows):
                units = {}
                prices.add_listings([{"item": 42, "quantity": q, "buyout": total}
                                     for total, q in reversed(rows)], units)
                self.assertEqual(prices.market_price(units[42]), (expected, sum(q for _, q in rows)))
                result = subprocess.run([os.environ["LUA"], "-e", lua], check=True,
                                        input="\n".join(f"{p} {q}" for p, q in rows),
                                        capture_output=True, text=True)
                self.assertEqual(int(result.stdout), expected)
