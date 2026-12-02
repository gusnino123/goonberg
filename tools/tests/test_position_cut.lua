local fi, env = dofile("tools/tests/addon.lua")
env.UnitName = function() return "Tester" end
local realm = {ledger={Tester={entries={
  {t=1,k="buy",i="Ore",q=2,g=10000,f=0,v=2},
  {t=2,k="sale",i="Ore",q=1,g=10000,f=500,v=2},
}}}}
fi.Realm = function() return realm end
fi.CutRate = function(self) return self.market == "neutral" and 0.15 or 0.05 end
fi.load("Ledger")
fi.Ledger.PriceByName = function() return 10000 end
for _, sample in ipairs({{"home",9500},{"neutral",8500},{"home",9500}}) do
  fi.market = sample[1]
  local p = fi.Ledger:Positions(0)[1]
  assert(p.openUnits == 1 and p.openCost == 5000, "value the remaining inventory only")
  assert(p.openValue == sample[2], "wrong net liquidation estimate on " .. fi.market)
  assert(p.unrealized == sample[2]-5000 and p.proceeds == 9500, "realized proceeds use the actual invoice")
end
