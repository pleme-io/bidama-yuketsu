use("yuketsu", %i[live loaded])
use("yuketsu/hon", [:shelf])
use("yuketsu/kumu", [:items])
use("yuketsu/utsusu", [:test_form])

def main()
  p = loaded(items(read_file(argv_get(1))), shelf(read_file(argv_get(0))))
  t = find(p.tests, (t) -> contains?(t.name, argv_get(2)))
  f = live(p, test_form(p.c, t.d))
  if t.seeded
    f(1)
  else
    f()
  end
end
