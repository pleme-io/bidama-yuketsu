@moduledoc """
yuketsu: Blood programs run by blue. A Blood file is read, lowered to the tatara-lisp tree blue runs, and evaluated with blue's own words behind it.

    passed(ran(quiet, "test \"one\" { assert(1 + 1 == 2) }", {})) #=> 1
"""

use("junjo", [:sort])
use("moji", %i[after_first trim])
use("retsu", %i[first flat_map rest])
use("settei")
use("tsugiki/kumiki")
use("tsugiki/kura")
use("tsugiki/kurai")
use("tsugiki/nagare")
use("tsugiki/namamoji")
use("tsugiki/tanzou", [:runs_here?])
use("tsugiki/touketsu", %i[reached tried valued written])
use("tsugiki/yado", %i[given host_word])
use("umu", %i[from_nil value_or])
use("yuketsu/hagane", [:cast_from])
use("yuketsu/hasei", %i[derive filled])
use("yuketsu/hon", %i[index packed shelf value_or_none])

use(
  "yuketsu/jiban",
  %i[cleared grounded regioned side_by_side system_word through_lent]
)

use(
  "yuketsu/junban",
  %i[
    all_of
    all_on
    atomic_word
    fork
    idle
    on_their_own
    patient
    performed
    performed_on
    raced
    raced_ok
    raced_on
    scoped
    shielded
    timed
    timed_on
    turn_word
  ]
)

use("yuketsu/kaji", [:quickened])
use("yuketsu/kumu", %i[items stored])
use("yuketsu/madoguchi", [:c_word])
use("yuketsu/miyaku", %i[COUNTS MOST_ITEMS ROOM as_result made word words])
use("yuketsu/taba", %i[flipped lanes vector_word])

use(
  "yuketsu/utsusu",
  %i[definition entry_form method_fn program refuse test_form tests wanted]
)

@doc """
named_in: the runtime's words and the definitions a form names.
"""
def named_in(form)
  tsugiki::kumiki::symbols(form, %w[rt- g_])
end

@doc """
live: a form of a program as a value blue calls, given the runtime and the definitions it names.
"""
def live(p, form)
  tsugiki::kumiki::bound(
    form,
    tsugiki::kumiki::symbols(form, %w[rt- g_]),
    fn(n)
      if starts_with?(n, "rt-")
        word_of(p, after_first(n, "rt-"))
      else
        known(p, n)
      end
    end
  )
end

ALL = reduce(
  (m, kv) -> assoc(m, kv[0], kv[1]),
  words,
  [
    ["all-of", all_of],
    ["all-on", all_on],
    ["atomic-word", atomic_word],
    ["flipped", flipped],
    ["copied", yuketsu::madoguchi::copied],
    [
      "defer-step",
      fn(steps, always, f)
        tsugiki::nagare::defer_step(steps, always, () -> shielded(f))
      end
    ],
    ["fork", fork],
    ["host-word", (name, _ts, xs) -> host_word(name, xs)],
    ["lanes", lanes],
    ["perform", performed],
    ["raced", raced],
    ["raced-ok", raced_ok],
    ["raced-on", raced_on],
    ["scoped", scoped],
    ["side-by-side", side_by_side],
    ["timed", timed],
    ["timed-on", timed_on],
    ["turn-word", turn_word],
    ["vector-word", vector_word]
  ]
)

PLAIN = %w[std.Option std.Result]
WAIT_MS = 20000

@doc """
addressed?: whether a run asked for memory with addresses.
"""
def addressed?(config)
  config[:at] != nil and config.at.memory == "addressed"
end

@doc """
own_tasks?: whether a run asked for Blood's own task library.
"""
def own_tasks?(config)
  config[:at] != nil and config.at.tasks == "coroutines"
end

@doc """
quoted: the node a quote becomes: the whole tree, beside the number of its flat form when it has one.
"""
def quoted(tree, vs, parts)
  whole = filled(tree, vs)
  if parts.nil?
    made("std.meta.ExprNode", "Ast", 0, ["ast"], [whole])
  else
    made(
      "std.meta.ExprNode",
      "Quoted",
      0,
      %w[expr site ast],
      [parts, "", whole]
    )
  end
end

@doc """
reads_nodes?: whether a program reads the nodes a deriver writes: it names their type, or the list a plan keeps them in.

    [reads_nodes?([{k: :field, o: {k: :id, n: "b"}, n: "exprs"}]), reads_nodes?({n: "std.meta.ExprNode", a: []}), reads_nodes?([{k: :id, n: "a"}])] #=> [true, true, false]
"""
def reads_nodes?(x)
  if map?(x)
    node_name?(x[:n]) or
      x[:name] == "exprs" or
      any?((kv) -> reads_nodes?(kv[1]), map_entries(x))
  elsif list?(x)
    any?(reads_nodes?, x)
  else
    false
  end
end

def node_name?(n)
  string?(n) and (n == "exprs" or n == "ExprNode" or ends_with?(n, ".ExprNode"))
end

def word_of(p, n)
  f = if n == "quoted"
    (id, vs, parts) -> quoted(cell_get(p.c.quotes)[id], vs, parts)
  elsif n == "word"
    fn(name, x, args)
      own = if map?(x) and x[:s] != nil and not member?(x.s, PLAIN)
        method_fn(p.c, {n: x.s, a: []}, name)
      end
      if own.nil?
        word(name, x, args)
      else
        f2 = live(p, wanted(p.c, own))
        f2(*cons(x, args))
      end
    end
  elsif addressed?(p.config) and (n == "intrinsic" or n == "atomic-word")
    grounded(get(ALL, n), (t) -> only_field(p.c, t))
  elsif n == "provided" and addressed?(p.config)
    regioned
  elsif n == "defer-step" and own_tasks?(p.config)
    tsugiki::nagare::defer_step
  elsif n == "perform"
    memory = addressed?(p.config)
    does = if own_tasks?(p.config)
      performed_on
    else
      performed
    end
    fn(service, op, args, spare, base)
      own = if memory and (base.nil? or string?(base))
        system_word(service, op)
      end
      does(
        service,
        op,
        args,
        spare,
        if string?(base)
          own or on_lent(c_word(base))
        else
          base or own
        end
      )
    end
  else
    get(ALL, n)
  end
  if p.traced
    (*xs) -> named_break(n, () -> f(*xs))
  else
    f
  end
end

def on_lent(f)
  if f != nil
    (*xs) -> through_lent(xs, () -> f(*xs))
  end
end

@doc """
only_field: the one field of a struct that has one, by the struct's name, else nil.
"""
def only_field(c, t)
  d = get(yuketsu::utsusu::tables(c, :types), t)
  if d != nil and d.k == :struct and length(d.fields) == 1
    d.fields[0]
  end
end

@doc """
known: a definition by its symbol. It is lowered at its first call, so a program pays only for what it runs, and a constant is worked out once.
"""
def known(p, n)
  kept = get(cell_get(p.made), n)
  if kept != nil
    kept
  else
    held = cell(nil)
    f = if p.traced
      (*xs) -> named_break(n, () -> apply(ready(p, n, held), xs))
    else
      stub(p, n, held)
    end
    cell_put(p.made, assoc(cell_get(p.made), n, f))
    f
  end
end

@doc """
stub: what stands for a definition until it is called, taking as many values as the definition does; a call after the first costs one read of a cell.
"""
def stub(p, n, held)
  d = get(yuketsu::utsusu::tables(p.c, :fns), get(cell_get(p.c.asked), n).full)
  size = if d != nil
    length(d.params)
  end
  if size == 1
    (a) -> (cell_get(held) or ready(p, n, held))(a)
  elsif size == 2
    (a, b) -> (cell_get(held) or ready(p, n, held))(a, b)
  elsif size == 3
    (a, b, x) -> (cell_get(held) or ready(p, n, held))(a, b, x)
  else
    (*xs) -> apply(cell_get(held) or ready(p, n, held), xs)
  end
end

@doc """
named_break: a call whose fault, when it is blue's own and not Blood's, says which Blood functions it came through.
"""
def named_break(n, body)
  body()
rescue e
  if starts_with?(to_s(e.kind), "guest_") and e.kind != :guest_missing
    raise(e)
  else
    raise(e.kind, "#{e.message} < #{n}")
  end
end

def ready(p, n, held)
  if cell_get(held).nil?
    d = definition(p.c, get(cell_get(p.c.asked), n))
    if p.config.run.forms
      write_stderr("#{n} #{to_s(d.form)}#{line_break}")
    end
    f = quickened(p, n, d.form, live(p, d.form))
    cell_put(
      held,
      if d.fixed
        kept(f)
      else
        f
      end
    )
  end
  cell_get(held)
end

def kept(f)
  value = cell(nil)
  fn()
    if cell_get(value).nil?
      cell_put(value, [f()])
    end
    first(cell_get(value))
  end
end

@doc """
finder: brings in the items of the files that write a name, each file once, by a shelf of names.
"""
def beside(config, books, path)
  packed(
    books,
    path,
    filter(
      (r) -> r != "",
      split(value_or(from_nil(config.run.packages), ""), ":")
    ),
    config.store.dir
  )
end

def finder(config, books)
  seen = cell({})
  fn(key)
    paths = filter(
      (p) -> get(cell_get(seen), p).nil?,
      value_or_none(get(books, key))
    )
    flat_map(
      take(1, paths),
      fn(p)
        cell_put(seen, assoc(cell_get(seen), p, true))
        begin
          stored(config.store.dir, p)
        rescue e
          refuse("the text of `#{p}`: #{e.message}")
        end
      end
    )
  end
end

@doc """
loaded: a Blood program ready to run: nothing of it is lowered yet.
"""
def loaded(config, its, books)
  cell_put(ROOM, value_or(from_nil(config.run[:items]), MOST_ITEMS))
  over = value_or_none(books["#layers"])
  asks = value_or(from_nil(config.run[:quotes]), "asked")
  p = {
    c: program(append(over, its), finder(config, books), config.run.traced),
    config:,
    made: cell({}),
    tests: tests(its),
    traced: config.run.traced
  }
  cell_put(p.c.opened, asks == "flat" or asks == "asked" and reads_nodes?(its))
  cell_put(
    p.c.deriver,
    fn(target, trait)
      derive(
        p.c,
        target,
        trait,
        (f, xs) -> called(p, f, xs),
        (name) -> called(p, name, [])
      )
    end
  )
  p
end

@doc """
called: a Blood definition called from blue, its failure as Blood's `Result`.
"""
def called(p, full, xs)
  f = live(p, wanted(p.c, full))
  as_result(() -> f(*xs)).p[0]
end

def outcome(p, t)
  patient(1_000_000 * value_or(from_nil(p.config.run[:wait_ms]), WAIT_MS))
  cell_put(
    COUNTS,
    if p.config.run[:counts] == "unmeasured"
      []
    end
  )
  o = played(t, () -> live(p, test_form(p.c, t.d)))
  if o.state == :fail or o.state == :missing
    restarted
  end
  told_apart(o, value_or(from_nil(cell_get(COUNTS)), []))
end

@doc """
told_apart: the outcome of a test that read counts of a machine blue does not have: one that ends is `:unmeasured`, since its answers hold and its budget was not measured, and one that fails is missing the count.

    told_apart({name: "t", state: :pass, why: ""}, ["perf.heap_allocs"]).state #=> :unmeasured
"""
def told_apart(o, counts)
  if counts == [] or o.state == :skip or o.state == :missing
    o
  elsif o.state == :pass
    {name: o.name, state: :unmeasured, why: join(counts, " ")}
  else
    {
      name: o.name,
      state: :missing,
      why: "the count `#{first(counts)}` of a machine blue does not have: #{o.why}"
    }
  end
end

@doc """
restarted: this run after a test that stopped: what the test held, a lock or a waiting task, is gone.
"""
def restarted()
  idle
  cleared
end

def played(t, body)
  if t.left != nil
    {name: t.name, state: :skip, why: t.left}
  else
    f = body()
    map(
      fn(seed)
        f(
          *if t.seeded
            [seed]
          else
            []
          end
        )
      end,
      if t.seeded
        range(8)
      else
        [0]
      end
    )
    {name: t.name, state: :pass, why: ""}
  end
rescue :guest_missing as e
  {name: t.name, state: :missing, why: e.message}
rescue :guest_fail as e
  {
    name: t.name,
    state: :fail,
    why: "guest_fail: #{e.message}: #{spoken(e.data)}"
  }
rescue e
  {name: t.name, state: :fail, why: "#{e.kind}: #{e.message}"}
end

def spoken(v)
  if map?(v) and v[:s] != nil
    "#{v.s}#{if v.v.nil? or v.v == ""
  ""
else
  ".#{v.v}"
end}(#{join(map(spoken, v.p), ", ")})"
  else
    to_s(v)
  end
end

@doc """
quiet: the settings of a run that says nothing extra and keeps nothing, for a caller with no settings of its own.

    quiet.run.traced #=> false
"""
def quiet()
  {run: {traced: false, forms: false}, store: {dir: nil}}
end

@doc """
ran: each test of a Blood text with its outcome: `:pass`, `:fail`, `:skip` when Blood leaves it out here, or `:missing` when it reaches a form not lowered yet. A seeded test runs on seeds 0 to 7, as Blood runs it.
"""
def ran(config, text, books)
  p = loaded(config, items(text), books)
  map((t) -> outcome(p, t), p.tests)
end

@doc """
passed: how many outcomes passed.

    passed([]) #=> 0
"""
def passed(outs)
  length(filter((o) -> o.state == :pass, outs))
end

def report(config, path, books)
  told(path, ran(config, read_file(path), books))
rescue e
  "#{path}: not run: #{e.kind}: #{e.message}"
end

def told(path, outs)
  lost = filter((o) -> o.state != :pass, outs)
  "#{path}: #{passed(outs)} of #{length(outs)}#{join(map((o) -> "#{line_break}  #{o.state} #{o.name}: #{o.why}", lost), "")}"
end

@doc """
tally: each test of a file from the `from`th on, each written as one line when it ends: file, test, outcome and why. A line that starts with `>` names the test that starts, so a run that is stopped says where.
"""
def tally(config, path, books, from)
  p = loaded(config, items(read_file(path)), books)
  map(
    fn(t)
      write_stdout(">\t#{plain(t.name)}#{line_break}")
      o = outcome(p, t)
      write_stdout(
        "#{join([path, plain(o.name), to_s(o.state), plain(o.why)], "\t")}#{line_break}"
      )
    end,
    drop(from, p.tests)
  )
rescue e
  write_stdout(
    "#{join([path, "", "unread", plain("#{e.kind}: #{e.message}")], "\t")}#{line_break}"
  )
end

def plain(text)
  replace(replace(text, "\t", " "), line_break, " ")
end

@doc """
configured: the shelf of the library that the settings name, kept by the list of its files and their text.
"""
def configured(config)
  if config.library.dir.nil?
    raise(
      :bad_option,
      "`-` names the library of `library.dir`, which is not set: YUKETSU_LIBRARY__DIR, or library.dir in ~/.config/yuketsu/yuketsu.yaml"
    )
  end
  files = sort(
    filter((p) -> ends_with?(p, ".blood"), walk_dir(config.library.dir))
  )
  told = join(map((p) -> "#{p} #{blake3_hex(read_file(p))}", files), line_break)
  found = tsugiki::kura::kept(
    config.store.dir,
    index,
    told,
    () -> shelf(index(files)),
    (x) -> x
  )
  assoc(
    found,
    "#layers",
    filter(
      (p) -> p != "",
      split(value_or(from_nil(config.library.layers), ""), ":")
    )
  )
end

@doc """
opened: a shelf read from its file, with the items of the layers it names, which win over the library's own.
"""
def opened(config, path)
  books = if path == "-"
    configured(config)
  else
    shelf(read_file(path))
  end
  assoc(
    books,
    "#layers",
    flat_map(
      flat_map(
        value_or_none(books["#layers"]),
        (p) -> tsugiki::kurai::layers(p, ".blood", config.at)
      ),
      (p) -> stored(config.store.dir, p)
    )
  )
end

@doc """
frozen: a file of Blood tests as the text of one form: its definitions, then the list of its tests, each with its name, whether it takes seeds, why it is left out, and its body.
"""
def frozen(p, shown)
  bodies = map((t) -> tried((_n) -> (t.form)(), t.name), shown)
  own = cell({})
  named = (form) -> append(named_in(form), methods(p, own, form))
  asked = reached(
    flat_map(bodies, named),
    named,
    fn(n)
      if starts_with?(n, "rt-")
        [first(read_forms("thaw-of")), after_first(n, "rt-")]
      else
        d = definition(p.c, get(cell_get(p.c.asked), n))
        if d.fixed
          [first(read_forms("thaw-held")), d.form]
        else
          d.form
        end
      end
    end
  )
  told_tests = map(
    fn(i)
      t = shown[i]
      "(list #{written(t.name)} #{written(t.seeded)} #{written(t.left)} #{written(bodies[i])})"
    end,
    range(length(bodies))
  )
  unlines(
    [
      "(lambda (thaw-of thaw-held thaw-lost) (begin",
      join(
        map((kv) -> "(define #{kv[0]} #{kv[1]})", map_entries(asked)),
        line_break
      ),
      "(list (hash-map #{join(map((kv) -> "#{written(kv[0])} #{kv[1]}", map_entries(cell_get(own))), " ")})",
      "(list #{join(map(quote_text, cell_get(p.c.quotes)), line_break)})",
      "(list #{join(told_tests, line_break)}))))"
    ]
  )
end

def quote_text(tree)
  valued(tree)
rescue _e
  "()"
end

@doc """
methods: the definitions a form may reach by a word whose owner only a run knows: each type of the program that has a method of that name. `own` keeps them by type and name.
"""
def methods(p, own, form)
  flat_map(
    words_said(form),
    fn(name)
      flat_map(
        map(first, map_entries(cell_get(p.c.types))),
        fn(t)
          key = "#{t}.#{name}"
          f = if get(cell_get(own), key).nil? and not member?(t, PLAIN)
            method_fn(p.c, {n: t, a: []}, name) rescue nil
          end
          if f.nil?
            []
          else
            n = to_s(wanted(p.c, f))
            cell_put(own, assoc(cell_get(own), key, n))
            [n]
          end
        end
      )
    end
  )
end

def words_said(form)
  if not list?(form) or form == []
    []
  else
    inner = flat_map(form, words_said)
    if length(form) > 1 and
        symbol?(form[0]) and
        to_s(form[0]) == "rt-word" and
        string?(form[1])
      cons(form[1], inner)
    else
      inner
    end
  end
end

@doc """
freeze: writes a file of Blood tests as a blue program beside its forms: `OUT.b` and `OUT-HASH.forms`. `whole` freezes its `main` in place of its tests. The hash is in the program's text, so blue compiles it again when the forms change.
"""
def freeze(config, path, books, out, whole)
  p = loaded(config, items(read_file(path)), books)
  door = if whole
    "thawed_main"
  else
    "thawed"
  end
  text = frozen(
    p,
    if whole
      [{name: "main", seeded: false, left: nil, form: () -> entry_form(p.c)}]
    else
      map(
        fn(t)
          {
            name: t.name,
            seeded: t.seeded,
            left: t.left,
            form: () -> test_form(p.c, t.d)
          }
        end,
        p.tests
      )
    end
  )
  forms = "#{out}-#{join(take(16, chars(blake3_hex(text))), "")}.forms"
  write_file(forms, text)
  write_program(
    "#{out}.b",
    unlines(
      [
        "use(\"yuketsu\", [:#{door}])",
        "",
        "defmacro absorbed()",
        "  nth(0, read_forms(read_file(#{json_write(forms)})))",
        "end",
        "",
        "def main()",
        "  exit_with(#{door}(#{json_write(path)}, absorbed()))",
        "end"
      ]
    )
  )
end

@doc """
opened_ice: a frozen program with the runtime given to it: its methods, its quotes and what it runs.
"""
def opened_ice(program)
  held = {own: cell({}), quotes: cell([])}
  made_up = program((n) -> frozen_word(held, n), kept, lost)
  cell_put(held.own, made_up[0])
  cell_put(held.quotes, made_up[1])
  made_up
end

@doc """
thawed_main: runs a frozen program's `main` with the arguments of this one, and answers its status.
"""
def thawed_main(_path, program)
  status = opened_ice(program)[2][0][3]()
  if integer?(status)
    status
  else
    0
  end
end

@doc """
thawed: runs a frozen file of tests, says how each ended, and answers 0 when none was lost.
"""
def thawed(path, program)
  traced = settei::settled("yuketsu", MODEL, {mode: :enforce}).run.traced
  made_up = opened_ice(program)
  outs = map(
    fn(t)
      began = now_ms
      o = played({name: t[0], seeded: t[1], left: t[2]}, () -> t[3])
      if traced
        write_stderr(
          "#{join([path, plain(o.name), to_s(o.state), plain(o.why), to_s(now_ms - began)], "\t")}#{line_break}"
        )
      end
      o
    end,
    made_up[2]
  )
  write_stdout("#{told(path, outs)}#{line_break}")
  if passed(outs) + length(filter((o) -> o.state == :skip, outs)) ==
      length(outs)
    0
  else
    1
  end
end

def frozen_word(held, n)
  if n == "quoted"
    (id, vs, parts) -> quoted(cell_get(held.quotes)[id], vs, parts)
  elsif n == "word"
    fn(name, x, args)
      f = if map?(x) and x[:s] != nil
        get(cell_get(held.own), "#{x.s}.#{name}")
      end
      if f.nil?
        word(name, x, args)
      else
        f(*cons(x, args))
      end
    end
  else
    get(ALL, n)
  end
end

def lost(kind, message)
  raise(first(read_forms(":#{kind}")), message)
end

@doc """
performed_main: runs a Blood program's `main` with its arguments, and answers its exit status.
"""
def performed_main(config, path, books, args)
  given(args)
  p = loaded(config, items(read_file(path)), books)
  status = live(p, entry_form(p.c))()
  if integer?(status)
    status
  else
    0
  end
end

@doc """
PROFILES: what `run.like` may name beside blue itself: the position on each axis at which a Blood program behaves as Blood runs it.

    PROFILES.blood.numbers #=> "native"
"""
PROFILES = {
  blood: {
    numbers: "native",
    memory: "addressed",
    tasks: "coroutines",
    text: "bytes"
  }
}

def axis_knob(axis, doc)
  settei::knob(
    nil,
    {
      type: :text,
      choices: get(tsugiki::kurai::AXES, axis).all,
      doc: "#{doc}; unset, the position `run.like` gives"
    }
  )
end

@doc """
placed: the position each axis holds for a run, with a word on stderr for each one the profile asks for that is not built.
"""
def placed(config)
  out = tsugiki::kurai::positions(PROFILES, config.run.like, config.at)
  map(
    fn(a)
      write_stderr(
        "yuketsu: `#{a}` keeps blue's default: what `#{config.run.like}` asks for is not built yet#{line_break}"
      )
    end,
    out.short
  )
  if out.at.tasks == "coroutines" and out.at.memory != "addressed"
    raise(
      :bad_option,
      "`tasks: coroutines` runs Blood's own task library, which needs `memory: addressed`"
    )
  end
  on_their_own(out.at.tasks == "coroutines")
  tsugiki::namamoji::carried(out.at.text == "bytes")
  if out.at.numbers == "native" and not runs_here?
    write_stderr(
      "yuketsu: `numbers` stays on the VM: machine code is made for x86-64 Linux only#{line_break}"
    )
    assoc(out.at, :numbers, "vm")
  else
    out.at
  end
end

MODEL = {
  at: {
    numbers: axis_knob(:numbers, "how typed loops run"),
    memory: axis_knob(:memory, "what a pointer is"),
    tasks: axis_knob(:tasks, "what a task runs on"),
    text: axis_knob(:text, "what a text may hold")
  },
  native: {
    small_cycles: settei::knob(
      100_000,
      {
        doc: "a call that takes fewer processor cycles than this is small: its function moves to the VM, where starting costs nothing"
      }
    ),
    start_ms: settei::knob(
      5,
      {
        doc: "what starting a native program costs, in milliseconds: a small function whose call on the VM takes longer goes back to machine code for good"
      }
    )
  },
  library: {
    dir: settei::knob(
      nil,
      {
        type: :text,
        doc: "the folder of Blood's own library; unset, no Blood program runs without a shelf of its own"
      }
    ),
    layers: settei::knob(
      nil,
      {
        type: :text,
        doc: "the layers that win over the library, with `:` between them: a file, or a folder whose `at/AXIS/POSITION.blood` holds only at that position"
      }
    )
  },
  run: {
    like: settei::knob(
      "blue",
      {
        choices: %w[blue blood],
        doc: "the language a program behaves as: blue's own defaults, or Blood's on every axis"
      }
    ),
    traced: settei::knob(
      false,
      {doc: "say each definition that is refused, and each test as it ends"}
    ),
    forms: settei::knob(false, {doc: "say each lowered form as it is made"}),
    items: settei::knob(
      MOST_ITEMS,
      {
        min: 1,
        doc: "the most items one list may be made with; blue holds an item in 16 bytes, so the default is 2 GiB"
      }
    ),
    counts: settei::knob(
      "refused",
      {
        choices: %w[refused unmeasured],
        doc: "a test that reads Blood's counts of a machine, such as its allocations: refused by name, or run with counts of nothing and told apart as `unmeasured`"
      }
    ),
    quotes: settei::knob(
      "asked",
      {
        choices: %w[asked flat whole],
        doc: "how a deriver's `quote` stands in its builder: whole, as one node, or flat, each part a node as Blood writes it, which is asked for by a program that reads those nodes"
      }
    ),
    wait_ms: settei::knob(
      WAIT_MS,
      {
        min: 1,
        doc: "the longest a test waits for something outside, such as a peer; a program waits as long as it takes"
      }
    ),
    packages: settei::knob(
      nil,
      {
        type: :text,
        doc: "the folders a package named in a manifest is looked for in, with `:` between them"
      }
    )
  },
  store: {
    dir: settei::knob(
      nil,
      {
        type: :text,
        doc: "the folder that keeps each parsed file by its content; unset, every run parses again"
      }
    )
  }
}

def main(args)
  settled = settei::settled("yuketsu", MODEL, {mode: :enforce})
  config = assoc(settled, :at, placed(settled))
  if first(args) == "index"
    layers = map((p) -> "#layers\t#{p}#{line_break}", drop(2, args))
    write_stdout(
      json_write(
        shelf(
          "#{join(layers, "")}#{index(split(trim(read_file(args[1])), line_break))}"
        )
      )
    )
  elsif first(args) == "cast"
    write_stdout(
      cast_from(
        items(read_file(args[1])),
        finder(config, beside(config, opened(config, "-"), args[1]))
      )
    )
    0
  elsif first(args) == "freeze"
    freeze(
      config,
      args[2],
      beside(config, opened(config, args[1]), args[2]),
      args[3],
      args[4] == "main"
    )
    0
  elsif first(args) == "run"
    performed_main(
      config,
      args[2],
      beside(config, opened(config, args[1]), args[2]),
      drop(3, args)
    )
  elsif first(args) == "tally"
    tally(
      config,
      args[2],
      beside(config, opened(config, args[1]), args[2]),
      to_int(args[3])
    )
    0
  else
    books = opened(config, first(args))
    map(
      fn(p)
        write_stdout(
          "#{report(config, p, beside(config, books, p))}#{line_break}"
        )
      end,
      rest(args)
    )
    0
  end
end

test "a program runs with its own types, loops and failures"
  text = unlines(
    [
      "struct Point { x: i64, y: i64 }",
      "fn double(n: u64) -> u64 { n * 2 }",
      "test \"math\" { assert(double(4) == 8) }",
      "test \"loops\" { let mut t: u64 = 0",
      "  for i in 0..5 { t += i }",
      "  assert(t == 10) }",
      "test \"wrong\" { assert(1 == 2) }"
    ]
  )
  assert map((o) -> o.state, ran(quiet, text, {})) == %i[pass pass fail]
end

test "a program reads the host through its layer", {
  kind: :integration,
  allow: %i[entropy filesystem terminal]
}
  assert ALL["host-word"]("host_exists", [], ["/nowhere/at/all"]) == [0, false]
end

test "a program serves a socket", {
  kind: :integration,
  allow: %i[clock entropy filesystem network terminal]
}
  text = join_lines(
    [
      "fn open_at(a: str) -> (i32, i32) = @intrinsic(\"host_net_listen\")",
      "fn dial(a: str, ms: i64) -> (i32, i32) = @intrinsic(\"host_net_dial\")",
      "fn take(fd: i32) -> (i32, i32) = @intrinsic(\"host_net_take\")",
      "fn port(fd: i32) -> (i32, u16) = @intrinsic(\"host_net_port\")",
      "fn read(fd: i32, n: u64) -> (i32, Vec<u8>) = @intrinsic(\"host_net_read\")",
      "fn write(fd: i32, bytes: [u8]) -> (i32, u64) = @intrinsic(\"host_net_write\")",
      "fn rest(fd: i32, out: bool, ms: i64) -> bool = @intrinsic(\"host_net_rest\")",
      "fn outside(ready: || -> bool, rest: |i64| -> bool) -> i32 = @intrinsic(\"turn_outside\")",
      "fn ready(fd: i32) { assert outside(|| rest(fd, false, 0), |ms| rest(fd, false, ms)) == 0 }",
      "test \"one asks and one answers\" {",
      "  let l = open_at(\"127.0.0.1:0\").1",
      "  let c = dial(\"127.0.0.1:${port(l).1}\", 1000).1",
      "  scope {",
      "    let t = fork {",
      "      ready(l)",
      "      let s = take(l).1",
      "      ready(s)",
      "      let _ = write(s, read(s, 9).1)",
      "    }",
      "    let _ = write(c, [1u8, 2u8, 3u8])",
      "    ready(c)",
      "    assert read(c, 9).1 == [1u8, 2u8, 3u8]",
      "  }",
      "}"
    ]
  )
  assert ran(quiet, text, {}) ==
    [{name: "one asks and one answers", state: :pass, why: ""}]
end

test "a bare `None` is a variant in a match, and a type keeps its own method beside a trait's"
  text = join_lines(
    [
      "fn kind(x: Option<i64>) -> i64 { match x { Some(1) => 1, None => 2, Some(_) => 3 } }",
      "test \"none\" { assert kind(.Some(5)) == 3; assert kind(.None) == 2; assert kind(.Some(1)) == 1 }",
      "trait Put { fn put(x: Self, base: i64) -> i64; }",
      "struct R { a: i64 }",
      "fn R.put(r: R) -> i64 { r.a }",
      "impl Put for R { fn put(x: Self, base: i64) -> i64 { x.a + base } }",
      "fn over<T: Put>(x: T) -> i64 { x.put(10) }",
      "test \"own\" { let r = R { a: 1 }; assert r.put() == 1; assert over(r) == 11 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""]]
end

test "a refined type's own name stops at a value that breaks its rule, and `check` answers"
  text = join_lines(
    [
      "pub type Pct = u64 where self <= 100",
      "fn same(n: u64) -> u64 { n }",
      "test \"keeps\" { assert Pct(same(100)) == 100 }",
      "test \"breaks\" { let _ = Pct(same(101)) }",
      "test \"asks\" { assert Pct.check(same(101)) is .None; assert Pct.check(same(100)) is .Some(100) }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:fail, "guest_assert: requires Pct"], [:pass, ""]]
end

test "an array of no items has the size 0"
  text = "pub fn std.mem.size_of<T>() -> u64 { 1u64 } test \"none\" { assert std.mem.size_of<[u8; 0]>() == 0u64; assert std.mem.size_of<[u16; 3]>() == 6u64 }"
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "a function passed by name tells a generic what it answers"
  text = join_lines(
    [
      "fn twice(x: u64) -> u32 { x.to_u32() * 2u32 }",
      "fn quiet(x: u64) { let _ = x }",
      "pub fn lib.size<T>() -> u64 = @intrinsic(\"size_of\")",
      "fn answer<T, U>(x: T, f: |T| -> U) -> u64 { let _ = f(x); lib.size<U>() }",
      "test \"a number\" { assert answer(1u64, twice) == 4u64 }",
      "test \"nothing\" { assert answer(1u64, quiet) == 0u64 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""]]
end

test "a program's own type is not taken for one the library has under the same name"
  text = join_lines(
    [
      "struct lib.Tok { a: u8 }",
      "pub fn lib.size<T>() -> u64 = @intrinsic(\"size_of\")",
      "pub fn lib.both<T>() -> u64 { lib.size<T>() }",
      "struct Tok { a: u64 }",
      "test \"mine\" { assert lib.both<Tok>() == 8u64 }",
      "test \"lib\" { assert lib.size<lib.Tok>() == 1u64 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""]]
end

test "a trait's function finds its type inside the type of an argument, or of what is asked for"
  text = join_lines(
    [
      "pub trait Bulk { fn some(_x: Vec<Self>) -> bool { false }  fn none() -> Option<Vec<Self>> { .None } }",
      "impl Bulk for u8 { fn some(_x: Vec<u8>) -> bool { true }  fn none() -> Option<Vec<u8>> { .Some([7u8]) } }",
      "impl Bulk for u16 {}",
      "test \"u8\" { let xs: Vec<u8> = [1u8]; assert Bulk.some(xs) }",
      "test \"u16\" { let xs: Vec<u16> = [1u16]; assert !Bulk.some(xs) }",
      "test \"asked\" { let a: Option<Vec<u8>> = Bulk.none(); assert a is .Some(_); let b: Option<Vec<u16>> = Bulk.none(); assert b is .None }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""], [:pass, ""]]
end

test "`??` answers for the call at its left, not for a failure in that call's arguments"
  text = join_lines(
    [
      "struct Gone {}",
      "fn far(ok: bool) -> u64 fails { Gone } { if !ok { fail Gone {} }; 1u64 }",
      "fn near(n: u64, some: bool) -> Option<u64> { if some { .Some(n) } else { .None } }",
      "fn both(ok: bool, some: bool) -> u64 fails { Gone } { near(far(ok)?, some) ?? 9u64 }",
      "test \"a\" { assert both(true, true)? == 1u64; assert both(true, false)? == 9u64 }",
      "test \"b\" { assert try { let _ = both(false, true)?; false } catch { Gone {} => true } }",
      "test \"c\" { assert (far(false) ?? 4u64) == 4u64 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""], [:pass, ""]]
end

test "a test that stops while it holds a lock leaves none held for the next"
  text = join_lines(
    [
      "fn state(slot: u8) -> u64 = @intrinsic(\"rt_state_get\")",
      "fn keep(slot: u8, v: u64) = @intrinsic(\"rt_state_set\")",
      "test \"stops\" { keep(12u8, 1u64); assert state(12u8) == 2u64 }",
      "test \"next\" { assert state(12u8) == 0u64 }"
    ]
  )
  config = assoc(quiet, :at, {memory: "addressed"})
  assert map((o) -> o.state, ran(config, text, {})) == %i[fail pass]
end

test "where a library has its own words for tasks, each form for tasks becomes calls of them"
  text = join_lines(
    [
      "namespace std.time",
      "pub struct Duration { ns: i64 }",
      "namespace std.tasks",
      "pub struct Timeout {}",
      "pub struct ScopeFrame { room: u64 }",
      "pub struct Task<T, E> { out: Result<T, E> }",
      "pub fn co_scope<R>(limit: Option<u64>, body: |ScopeFrame| -> R) -> R { body(ScopeFrame { room: limit ?? 9u64 }) }",
      "pub fn co_fork<T, E>(f: ScopeFrame, job: || -> Result<T, E>) -> Task<T, E> { assert f.room == 2u64; Task<T, E> { out: job() } }",
      "pub fn co_arms(arms: [|| -> bool]) { for arm in arms { if arm() { break } } }",
      "pub fn co_elapsed(ns: u64) -> bool { ns == 7u64 }",
      "pub fn co_cancelled() -> bool { false }",
      "struct Gone {}",
      "fn gone() -> u64 fails { Gone } { fail Gone {} }",
      "test \"fork\" { let n = scope(max_concurrency = 2u64) { let t = fork { 4u64 }; t.out }; assert n is .Ok(4) }",
      "test \"all\" { let (a, b) = all { 1u64, 2u64 }; assert a + b == 3u64 }",
      "test \"all fails\" { assert try { let _ = all { 1u64, gone()? }?; false } catch { Gone {} => true } }",
      "test \"race\" { assert race { 5u64, 6u64 } == 5u64 }",
      "test \"late\" { assert try { with_timeout(std.time.Duration { ns: 0 }) { 1u64 }? == 0u64 } catch { Timeout {} => true } }",
      "test \"in time\" { assert try { with_timeout(std.time.Duration { ns: 7 }) { 1u64 }? == 1u64 } catch { Timeout {} => false } }"
    ]
  )
  assert map((o) -> [o.name, o.state, o.why], ran(quiet, text, {})) ==
    map(
      (n) -> [n, :pass, ""],
      ["fork", "all", "all fails", "race", "late", "in time"]
    )
end

test "a program names a C function by a word of its own and talks through a pipe", {
  kind: :integration,
  allow: %i[clock network]
}
  text = join_lines(
    [
      "struct Ends { r: i32, w: i32 }",
      "struct One { b: u8 }",
      "extern service Pipes {",
      "  fn pipe(mut ends: Ends) -> i32 = \"pipe\";",
      "  fn put(fd: i32, x: One, n: u64) -> i64 = \"write\";",
      "  fn take(fd: i32, mut x: One, n: u64) -> i64 = \"read\";",
      "}",
      "test \"pipe\" { provide { Pipes } {",
      "  let e = Ends { r: 0, w: 0 }; Pipes.pipe(mut e); assert e.r != e.w",
      "  let x = One { b: 0 }; assert Pipes.put(e.w, One { b: 9 }, 1) == 1",
      "  assert Pipes.take(e.r, mut x, 1) == 1; assert x.b == 9 } }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "a program that calls `fork` goes on twice, and each one has names of its own", {
  kind: :integration,
  allow: %i[clock network process]
}
  text = join_lines(
    [
      "struct Ends { r: i32, w: i32 }",
      "struct One { b: u8 }",
      "struct Code { raw: i32 }",
      "extern service Unix {",
      "  fn pipe(mut ends: Ends) -> i32 = \"pipe\";",
      "  fn split() -> i32 = \"fork\";",
      "  fn leave(code: i32) = \"_exit\";",
      "  fn reap(pid: i32, mut code: Code, how: i32) -> i32 = \"waitpid\";",
      "  fn shut(fd: i32) -> i32 = \"close\";",
      "  fn put(fd: i32, x: One, n: u64) -> i64 = \"write\";",
      "  fn take(fd: i32, mut x: One, n: u64) -> i64 = \"read\";",
      "}",
      "fn count(mut n: u8) { n += 1u8 }",
      "test \"both\" { provide { Unix } {",
      "  let e = Ends { r: 0, w: 0 }; Unix.pipe(mut e); let n = 4u8; let seen: Vec<u8> = Vec.new()",
      "  let pid = Unix.split()",
      "  if pid == 0 { Unix.shut(e.r); count(mut n); seen.push(n); Unix.put(e.w, One { b: seen[0] }, 1); Unix.leave(3) }",
      "  assert pid > 0; assert n == 4u8 && seen.len() == 0",
      "  let c = Code { raw: 0 }; assert Unix.reap(pid, mut c, 0) == pid; assert c.raw == 768",
      "  assert Unix.reap(pid, mut c, 0) == -1; assert Unix.shut(e.w) == 0",
      "  let x = One { b: 0 }; assert Unix.take(e.r, mut x, 1) == 1; assert x.b == 5",
      "  assert Unix.take(e.r, mut x, 1) == 0 } }",
      "test \"stops\" { provide { Unix } { let pid = Unix.split(); if pid == 0 { assert false }",
      "  let c = Code { raw: 0 }; Unix.reap(pid, mut c, 0); assert c.raw == 6 } }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""]]
end

test "a loop that edits its elements answers what `break` gives, or its `else`"
  text = join_lines(
    [
      "fn swap(mut v: Vec<u64>, n: u64) -> bool { for x in mut v { if x == n { x = 9u64; break true } } else { false } }",
      "test \"found\" { let v: Vec<u64> = [1u64, 2u64, 3u64]; assert swap(mut v, 2u64); assert v == [1u64, 9u64, 3u64] }",
      "test \"none\" { let v: Vec<u64> = [1u64, 2u64]; assert !swap(mut v, 5u64); assert v == [1u64, 2u64] }",
      "test \"no end\" { let v: Vec<u64> = [1u64, 2u64]; for x in mut v { x += 1u64 }; assert v == [2u64, 3u64] }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""], [:pass, ""]]
end

test "a layer that ends in `..` passes on what it does not name"
  text = join_lines(
    [
      "service S { fn a() -> i64; fn b() -> i64 }",
      "layer Whole: S { fn a() -> i64 { 1 } fn b() -> i64 { 2 } }",
      "layer Part: S needs { S } { fn a() -> i64 { 10 }",
      "  ..",
      "}",
      "test \"both\" { provide { Whole } { provide { Part } { assert S.a() + S.b() == 12 } } }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "a function a trait writes for all is found before the file of the type is read", {
  kind: :integration,
  allow: %i[entropy filesystem]
}
  dir = temp_dir("yuketsu-trait")
  write_file(
    "#{dir}/bulk.blood",
    join_lines(
      [
        "namespace bulk",
        "pub trait Bulk { fn put(x: Self) -> i32; fn some(_x: Vec<Self>) -> i32 { 9 } }"
      ]
    )
  )
  write_file(
    "#{dir}/of.blood",
    join_lines(
      ["namespace bulk", "impl Bulk for u16 { fn put(x: u16) -> i32 { 1 } }"]
    )
  )
  write_file(
    "#{dir}/main.blood",
    join_lines(
      [
        "namespace app",
        "pub fn main() -> i32 { let xs: Vec<u16> = [3u16]; bulk.Bulk.some(xs) }"
      ]
    )
  )
  write_file(
    "#{dir}/shelf",
    json_write(
      {
        "r:bulk.Bulk" => ["#{dir}/bulk.blood"],
        "m:u16.put" => ["#{dir}/of.blood"]
      }
    )
  )
  config = {
    library: {dir:, layers: nil},
    run: {traced: false, forms: false, packages: nil},
    store: {dir: "#{dir}/store"}
  }
  path = "#{dir}/main.blood"
  books = opened(config, "#{dir}/shelf")
  assert performed_main(config, path, beside(config, books, path), []) == 9
  rm_rf(dir)
end

test "a whole program runs, its names found on a shelf", {
  kind: :integration,
  allow: %i[entropy filesystem]
}
  dir = temp_dir("yuketsu")
  write_file(
    "#{dir}/half.blood",
    join_lines(["namespace math", "pub fn half(x: i64) -> i64 { x / 2 }"])
  )
  write_file(
    "#{dir}/main.blood",
    join_lines(
      ["namespace app", "pub fn main() -> i32 { math.half(14).to_i32() }"]
    )
  )
  write_file(
    "#{dir}/shelf",
    json_write({"f:math.half" => ["#{dir}/half.blood"]})
  )
  config = {
    library: {dir:, layers: nil},
    run: {traced: false, forms: false, packages: nil},
    store: {dir: "#{dir}/store"}
  }
  books = opened(config, "#{dir}/shelf")
  path = "#{dir}/main.blood"
  assert performed_main(config, path, beside(config, books, path), []) == 7
  own = opened(config, "-")
  assert performed_main(config, path, beside(config, own, path), []) == 7
  rm_rf(dir)
end

def kind_of(f)
  f()
  nil
rescue e
  e.kind
end

test "without a library in the settings, `-` is refused by name"
  none = {library: {dir: nil, layers: nil}, store: {dir: nil}}
  assert kind_of(() -> opened(none, "-")) == :bad_option
end

test "Blood's profile runs its loops as machine code where the machine can", {
  kind: :integration,
  allow: [:process]
}
  at = (like, own) -> placed({run: {like:}, at: own})
  assert at("blue", {}).numbers == "vm"
  assert at("blood", {numbers: "vm"}).numbers == "vm"
  want = if runs_here?
    "native"
  else
    "vm"
  end
  assert at("blood", {}).numbers == want
end

test "passed"
  assert passed([]) == 0
end

test "a write through the slice of a box is a write to what it holds, and a pop of nothing traps"
  text = unlines(
    [
      "namespace std",
      "pub fn std.buf.new<T>() -> buf<T> = @intrinsic(\"buf_new\")",
      "pub fn std.buf.push<T>(mut b: buf<T>, x: T) = @intrinsic(\"buf_push\")",
      "pub fn std.buf.pop<T>(mut b: buf<T>) -> T = @intrinsic(\"buf_pop\")",
      "pub struct std.Box<T> { slot: buf<T> }",
      "pub fn std.Box.view_of_mut<T>(mut b: std.Box<T>) -> [T] { b.slot }",
      "test \"written\" { let s = std.buf.new<u64>(); std.buf.push<u64>(mut s, 19u64); let b = std.Box<u64> { slot: s }",
      "  { let m = b.view_of_mut(); m[0] = 55u64 }; assert b.slot[0] == 55u64 }",
      "test \"empty\" { let s = std.buf.new<u64>(); let _ = std.buf.pop<u64>(mut s) }"
    ]
  )
  assert map((o) -> o.state, ran(quiet, text, {})) == %i[pass fail]
end

test "a map inside a value is equal in any order, is written through its values, and is sought by bytes"
  text = unlines(
    [
      "struct Held { m: Map<str, u64> }",
      "fn two(f: bool) -> Held { let m: Map<str, u64> = Map.new();",
      "  if f { m.insert(\"a\", 1u64); m.insert(\"b\", 2u64) } else { m.insert(\"b\", 2u64); m.insert(\"a\", 1u64) }; Held { m: m } }",
      "fn all(mut m: Map<str, u64>) { let v: [u64] = m.values_view_mut(); v[1] = 9u64 }",
      "test \"equal\" { assert two(true) == two(false); assert (two(true), 1u8) == (two(false), 1u8) }",
      "test \"written\" { let h = two(true); all(mut h.m); assert h.m.get(\"b\") == 9u64; assert h != two(true) }",
      "test \"bytes\" { let k: Vec<u8> = [97u8]; let z: Vec<u8> = [255u8]; let m = two(true).m",
      "  assert m.contains_bytes(k) && !m.contains_bytes(z) }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""], [:pass, ""]]
end

test "a `?` on a word that may fail leaves an option it answers as it is, called by name too"
  text = unlines(
    [
      "fn one(mut xs: Vec<Option<i32>>) -> Option<i32> fails { std.NotFound } { let x = xs.pop()?; x }",
      "fn two(mut xs: Vec<Option<i32>>) -> Option<i32> fails { std.NotFound } { let x = std.Vec.pop<Option<i32>>(mut xs)?; x }",
      "test \"kept\" { let xs: Vec<Option<i32>> = [Option.Some { value: 3i32 }, Option.None]",
      "  assert two(mut xs)? is Option.None; assert one(mut xs)? is Option.Some { value: q } && q == 3i32 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "a store through a value of writable slices is a store to the columns it shows"
  text = unlines(
    [
      "struct Rows { x: Vec<u64>, y: Vec<u64> }",
      "struct Shown { x: [u64], y: [u64] }",
      "fn Rows.shown_mut(mut r: Rows) -> Shown { let n = r.x.len(); Shown { x: r.x.slice_mut(0u64, n), y: r.y.slice_mut(0u64, n) } }",
      "test \"kept\" { let r = Rows { x: [1u64, 2u64], y: [3u64, 4u64] }; let v = r.shown_mut()",
      "  v.x[1] = v.x[1] + v.y[0]; v.y[0] = 9u64",
      "  assert r.x == [1u64, 5u64] && r.y == [9u64, 4u64] && v.x[1] == 5u64 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "a trait written for a type with a condition is the one its values answer to"
  text = unlines(
    [
      "pub type Low = u8 where self < 10u8",
      "trait Say { fn say(x: Self) -> str }",
      "impl Say for Low { fn say(x: Self) -> str { \"low\" } }",
      "impl Say for u8 { fn say(x: Self) -> str { \"any\" } }",
      "struct Pair { l: Low, a: u8 }",
      "fn of(x: Low) -> str { x.say() }",
      "test \"named\" { let p = Pair { l: 3u8, a: 3u8 }; let v: Vec<Low> = [1u8]",
      "  assert p.l.say() == \"low\" && p.a.say() == \"any\" && of(4u8) == \"low\" && v[0].say() == \"low\"",
      "  assert p.l == p.a && p.l + 1u8 == 4u8 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "a property runs its body on a tape for each trial and stops at one that breaks it"
  text = unlines(
    [
      "namespace std.tape",
      "pub struct std.Tape { s: u64 }",
      "pub fn std.tape.fresh(seed: u64) -> std.Tape { std.Tape { s: seed } }",
      "pub fn std.Tape.next(mut t: std.Tape) -> u64 { t.s += 1u64; t.s }",
      "test \"held\" { let n: u64 = 0; verify.property(name: \"up\", seed: 7u64, trials: 5u64) { mut t => let a = t.next(); let b = t.next(); assert b == a + 1u64; n += a }; assert n == 50u64 }",
      "test \"broken\" { verify.property(name: \"low\", seed: 7u64, trials: 5u64) { mut t => assert t.next() < 10u64 } }"
    ]
  )
  assert map((o) -> o.state, ran(quiet, text, {})) == %i[pass fail]
end

test "a failing call that answers an option may be asked and then given a value for none"
  text = unlines(
    [
      "namespace std",
      "pub enum std.Option<T> { Some { value: T }, None }",
      "pub struct std.NotFound {}",
      "fn next(i: u64) -> Option<str> fails { std.NotFound } { if i < 2u64 { .Some(\"ab\") } else { .None } }",
      "test \"held\" { let g: str = next(0)? ?? \"none\"; assert g == \"ab\"; let h: str = next(5)? ?? \"none\"; assert h.len() == 4 }"
    ]
  )
  assert map((o) -> o.state, ran(quiet, text, {})) == [:pass]
end

test "a test is given a value drawn from its tape for each parameter that is no seed"
  text = unlines(
    [
      "namespace std.tape",
      "pub struct std.Tape { s: u64 }",
      "pub fn std.tape.fresh(seed: u64) -> std.Tape { std.Tape { s: seed } }",
      "pub trait std.Draw { fn draw(mut t: std.Tape) -> Self }",
      "impl std.Draw for u8 { fn draw(mut t: std.Tape) -> u8 { t.s += 1u64; 9u8 } }",
      "test \"held\" (seed: u64, bound: u8, mut t: std.Tape) { assert bound == 9u8 && t.s == seed }"
    ]
  )
  assert map((o) -> o.state, ran(quiet, text, {})) == [:pass]
end

test "a default is made part by part, and a part with its own rule keeps it"
  text = unlines(
    [
      "namespace std",
      "pub trait std.Default { fn default() -> Self }",
      "struct Own { n: u64 }",
      "impl std.Default for Own { fn default() -> Self { Own { n: 3 } } }",
      "@derive(std.Default)",
      "struct Whole { pair: (u64, Own), few: [Own; 2] }",
      "test \"held\" { let w: Whole = std.Default.default(); assert w.pair.1.n == 3 && w.few.len() == 2 && w.few[1].n == 3 }"
    ]
  )
  assert map((o) -> o.state, ran(quiet, text, {})) == [:pass]
end

test "a list a type lends whole for writing is written in the value that has it"
  text = unlines(
    [
      "struct Held { items: Vec<u64> }",
      "fn Held.all_mut(mut h: Held) -> [u64] from { h } { let n: u64 = h.items.len(); std.buf.slice_mut(mut h.items, 0u64, n) }",
      "test \"held\" { let h = Held { items: [1, 2, 3] }; let s = h.all_mut(); s[1] = 9; assert h.items == [1, 9, 3] }"
    ]
  )
  assert map((o) -> o.state, ran(quiet, text, {})) == [:pass]
end

test "a word a trait gives a type of Blood's own is asked of the type, each time by its own parts"
  text = unlines(
    [
      "namespace std",
      "pub trait Named { fn named() -> str }",
      "impl Named for u64 { fn named() -> str { \"u64\" } }",
      "impl Named for bool { fn named() -> str { \"bool\" } }",
      "impl<T: Named> Named for Vec<T> { fn named() -> str { \"list of \".concat(T.named()) } }",
      "test \"held\" { assert Vec<bool>.named() == \"list of bool\"; assert Vec<u64>.named() == \"list of u64\"; assert u64.named() == \"u64\" }"
    ]
  )
  assert map((o) -> o.state, ran(quiet, text, {})) == [:pass]
end

test "a fraction written with no size is an f64 to a word for any type"
  text = unlines(
    [
      "fn twice<T: std.Add>(x: T) -> T { x + x }",
      "test \"held\" { assert twice(1.5) == 3.0; assert twice<f32>(1.5) == 3.0f32 }"
    ]
  )
  assert map((o) -> o.state, ran(quiet, text, {})) == [:pass]
end

test "a default left out before a block is read where the word was written"
  text = unlines(
    [
      "namespace far",
      "pub struct Room.Rule { size: u64 = 3u64 }",
      "pub fn Room.with(n: u64, rule: Room.Rule = Room.Rule {}, f: |u64| -> u64) -> u64 { f(n + rule.size) }",
      "namespace near",
      "test \"held\" { assert far.Room.with(1u64) { x => x * 2u64 } == 8u64 }"
    ]
  )
  assert map((o) -> o.state, ran(quiet, text, {})) == [:pass]
end

test "a layer finds the one it needs beside it, in any order"
  text = unlines(
    [
      "service Tick { fn now() -> u64 }",
      "service Tag { fn tag() -> u64 }",
      "layer Fixed: Tick { fn now() -> u64 { 100u64 } }",
      "layer Tagged: Tag needs { Tick } { fn tag() -> u64 { Tick.now() + 7u64 } }",
      "fn read() -> u64 needs { Tag } { Tag.tag() }",
      "test \"held\" { assert provide { Tagged, Fixed } { read() } == 107u64; assert provide { Fixed, Tagged } { read() } == 107u64 }"
    ]
  )
  assert map((o) -> o.state, ran(quiet, text, {})) == [:pass]
end

test "two traits give one type a function of one name, and each call means its own"
  text = unlines(
    [
      "namespace near",
      "trait Loose { fn eq(a: Self, b: Self) -> bool }",
      "struct Two { n: u64 }",
      "impl Loose for Two { fn eq(_a: Self, _b: Self) -> bool { true } }",
      "impl std.Eq for Two { fn eq(a: Self, b: Self) -> bool { a.n == b.n } }",
      "@derive(Eq) struct One { n: u64 }",
      "impl Loose for One { fn eq(_a: Self, _b: Self) -> bool { true } }",
      "test \"held\" { let a = Two { n: 1 }; let b = Two { n: 2 }; assert Loose.eq(a, b); assert !(a == b) }",
      "test \"derived\" { let a = One { n: 1 }; let b = One { n: 2 }; assert Loose.eq(a, b); assert !(a == b) }"
    ]
  )
  assert map((o) -> o.state, ran(quiet, text, {})) == %i[pass pass]
end

test "what a runtime writes at the address of a slice it was lent is in the caller's list"
  config = assoc(quiet, :at, {memory: "addressed", numbers: "vm"})
  text = unlines(
    [
      "fn place_of<T>(items: [T]) -> u64 = @intrinsic(\"rt_slice_ptr\")",
      "fn put(at: u64, off: u64, x: u8) = @intrinsic(\"rt_store_u8\")",
      "fn inner(mut out: [u8]) { put(place_of(out), 1u64, 9u8) }",
      "fn outer(mut out: [u8]) { inner(mut out) }",
      "test \"held\" { let b: Vec<u8> = [1, 2, 3]; outer(mut b); assert b == [1, 9, 3] }"
    ]
  )
  assert map((o) -> o.state, ran(config, text, {})) == [:pass]
end

test "a struct of writable slices, lent on to a word of a trait, writes the lists it was cut from"
  text = unlines(
    [
      "trait Table { fn store(mut t: Self, node: u64, v: u32) }",
      "struct Tab { entries: [u32], n: u64 }",
      "impl Table for Tab { fn store(mut t: Tab, node: u64, v: u32) { t.entries[node] = v } }",
      "fn deep<P: Table>(mut t: P) -> u64 { t.store(1u64, 6u32); 1u64 }",
      "test \"lent\" { let v: Vec<u32> = [0u32, 0u32, 0u32]",
      "  { let p = Tab { entries: v.slice_mut(1u64, 3u64), n: 2u64 }; let _ = deep(mut p); p.store(0u64, 5u32); assert p.entries[0] == 5u32 }",
      "  assert v == [0u32, 5u32, 6u32] }",
      "test \"written out\" { let v: Vec<u32> = [0u32, 0u32]",
      "  let a = deep(mut Tab { entries: v.slice_mut(0u64, 2u64), n: 2u64 }); assert v == [0u32, 6u32] && a == 1u64 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""]]
end

test "a chain of `??` groups to the right, and a fraction with no written size has the words of an f64"
  text = unlines(
    [
      "namespace std",
      "pub enum std.Option<T> { Some { value: T }, None }",
      "pub fn std.f64.is_big(x: f64) -> bool { x > 2.0 }",
      "fn o(n: u64) -> Option<u64> { if n > 0u64 { .Some(n) } else { .None } }",
      "test \"held\" { let a: u64 = o(0u64) ?? o(0u64) ?? o(3u64) ?? 4u64; assert a == 3u64; let x = 1.5; let y = x * 2.0; assert !x.is_big() && y.is_big() }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "a `prop` runs its body for 100 tapes, draws what it is given, and passes over what its `where` refuses"
  text = unlines(
    [
      "namespace std",
      "pub struct std.Tape { s: u64 }",
      "pub fn std.tape.fresh(seed: u64) -> std.Tape { std.Tape { s: seed } }",
      "pub struct std.gen.State { tape: std.Tape, events: Vec<u64> }",
      "pub struct std.gen.Handle { s: u64 }",
      "pub fn std.gen.open(move s: std.gen.State) -> std.gen.Handle { std.gen.Handle { s: s.tape.s } }",
      "pub fn std.gen.close(move h: std.gen.Handle) -> u64 { h.s }",
      "pub trait std.Draw { fn of(n: u64) -> Self }",
      "impl std.Draw for u64 { fn of(n: u64) -> u64 { n } }",
      "pub service std.Gen { fn at() -> u64 }",
      "pub layer std.Gen.Memory(h: std.gen.Handle): std.Gen { fn at() -> u64 { h.s } }",
      "pub fn std.Gen.any<T: std.Draw>() -> T needs { std.Gen } { T.of(std.Gen.at()) }",
      "prop \"held\" (a: u64) where a != 50u64 { assert a < 100u64 && a != 50u64 }",
      "prop \"broken\" { assert std.Gen.any<u64>() < 99u64 }"
    ]
  )
  assert map((o) -> [o.name, o.state], ran(quiet, text, {})) ==
    [["held", :pass], ["broken", :fail]]
end

test "names in two alternatives of a tuple pattern are each read from their own side"
  text = unlines(
    [
      "namespace std",
      "pub enum std.Option<T> { Some { value: T }, None }",
      "enum K { Bytes, Text }",
      "enum Ev { Bytes { start: u64, len: u64 }, Text { start: u64, len: u64 }, Break }",
      "fn pick(k: K, e: Ev) -> u64 { match (k, e) { (.Bytes, .Bytes { start, len }) | (.Text, .Text { start, len }) => start * 10 + len, _ => 0 } }",
      "fn sh(a: Option<(u64, u64)>, b: Option<(u64, u64)>) -> u64 { match (a, b) { (.Some((x, _)), .None) | (.None, .Some((_, x))) => x, _ => 9 } }",
      "test \"flat\" { assert pick(.Bytes, .Bytes { start: 1, len: 2 }) == 12 && pick(.Text, .Text { start: 3, len: 4 }) == 34 && pick(.Text, .Bytes { start: 1, len: 1 }) == 0 }",
      "test \"deep\" { assert sh(.Some((1, 2)), .None) == 1 && sh(.None, .Some((1, 2))) == 2 && sh(.None, .None) == 9 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""]]
end

test "labels before a trailing block fill the struct that stands before the block"
  text = unlines(
    [
      "struct Opt { name: str, n: u64 = 3 }",
      "fn run(o: Opt, body: |u64| -> bool) -> bool { body(o.n) && o.name == \"a\" }",
      "test \"block\" { assert run(name: \"a\", n: 4) { x => x == 4 }",
      "  assert run(name: \"a\") { x => x == 3 } }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "a writable slice picked by a test writes the list the test picked"
  text = unlines(
    [
      "struct Rows { a: Vec<u32>, b: Vec<u32> }",
      "fn fill(mut r: Rows, n: u64) { let a: [u32] = r.a.slice_mut(0u64, n)",
      "  let b: [u32] = r.b.slice_mut(0u64, n)",
      "  for i in 0..4 { let prev: [u32] = if i % 2 == 0 { a } else { b }",
      "    let cur: [u32] = if i % 2 == 0 { b } else { a }",
      "    for k in 0..n { cur[k] = prev[k] + 1 } } }",
      "test \"rows\" { let r = Rows { a: [0u32, 0u32, 0u32], b: [0u32, 0u32, 0u32] }",
      "  fill(mut r, 2); assert r.a == [4u32, 4u32, 0u32] && r.b == [3u32, 3u32, 0u32] }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "an argument that writes what the call lends is worked out before the loan"
  text = unlines(
    [
      "struct P { n: u64, log: Vec<u64> }",
      "fn P.take(mut p: P, k: u64) -> u64 { p.n += k; p.log.push(k); p.n }",
      "fn both(v: u64, mut p: P) -> u64 { p.n += 100; v + p.n }",
      "fn same<T>(move v: T, mut p: P) -> T { p.n += 1; v }",
      "test \"lent\" { let p = P { n: 1, log: [] }; assert both(p.take(2), mut p) == 106 && p.n == 103 && p.log == [2u64] }",
      "test \"open\" { let p = P { n: 1, log: [] }; assert same(p.take(2), mut p) == 3 && p.n == 4 && p.log == [2u64] }",
      "test \"built in\" { let p = P { n: 1, log: [] }; p.log.push(p.take(5)); assert p.log == [5u64, 6u64] && p.n == 6 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""], [:pass, ""]]
end

test "a `?` after a call that fails only as its closure does is about the value when the closure never fails"
  text = unlines(
    [
      "enum Error { Bad }",
      "struct S { n: u64 }",
      "fn put(mut s: S) fails { Error } { if s.n > 0 { fail .Bad }; s.n += 1 }",
      "fn lend<R>(mut s: S, f: |mut S| -> R fails E) -> R fails E { f(mut s)? }",
      "fn held(mut s: S) fails { Error } { lend<Result<(), Error>>(mut s) { mut x => try put(mut x) }? }",
      "fn asked(mut s: S) fails { Error } { lend<()>(mut s) { mut x => put(mut x)? }? }",
      "test \"value\" { let s = S { n: 0 }; held(mut s)?; assert s.n == 1 && (try held(mut s)).is_err() }",
      "test \"fault\" { let s = S { n: 0 }; asked(mut s)?; assert s.n == 1 && (try asked(mut s)).is_err() }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""]]
end

test "a shelved file that does not read is named, not taken for an empty one"
  path = "#{temp_dir("yuketsu-unread")}/broken.blood"
  write_file(path, join_lines(["namespace std.broken", "pub fn half( {"]))
  find_items = finder(quiet, {"f:std.broken.half" => [path]})
  why = begin
    find_items("f:std.broken.half")
  rescue e
    e.message
  end
  assert contains?(why, "broken.blood")
end

test "a test with a budget of allocations runs for its answers and is told apart"
  text = unlines(
    [
      "fn std.perf.heap_allocs() -> u64 = @intrinsic(\"perf.heap_allocs\")",
      "test \"kept\" { let a = std.perf.heap_allocs(); assert 1 + 1 == 2; assert std.perf.heap_allocs() - a <= 4 }",
      "test \"wants one\" { assert std.perf.heap_allocs() > 0 }",
      "test \"plain\" { assert 1 + 1 == 2 }"
    ]
  )
  states = (config) -> map((o) -> o.state, ran(config, text, {}))
  counting = assoc(quiet, :run, assoc(quiet.run, :counts, "unmeasured"))
  assert states(quiet) == %i[missing missing pass]
  assert states(counting) == %i[unmeasured missing pass]
end

test "a generic call inside another tells its type by its own arguments, not by the half the outer one knows"
  text = unlines(
    [
      "fn std.mem.size_of<T>() -> u64 = @intrinsic(\"size_of\")",
      "struct Box1<T> { held: T }",
      "fn opened<T>(move b: Box1<T>) -> T { b.held }",
      "fn size_in<T>(move o: Option<T>) -> u64 { std.mem.size_of<T>() }",
      "test \"nested\" { assert size_in(opened(Box1<Option<u32>> { held: .Some(1) })) == 4 }",
      "fn empty<T>() -> Option<T> { .None }",
      "test \"hoped\" { let o: Option<u16> = empty(); assert size_in(move o) == 2 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""]]
end

test "a closure writes what it is lent, whether it says so or only its place does"
  text = unlines(
    [
      "struct S { n: u64 }",
      "fn lent(mut s: S, body: (mut S) -> () fails E) fails E { body(mut s)? }",
      "fn S.up(mut s: S, by: u64) { s.n += by }",
      "test \"field\" { let s = S { n: 1 }; lent(mut s) { x => x.n += 1 }; assert s.n == 2 }",
      "test \"method\" { let s = S { n: 1 }; lent(mut s) { x => x.up(3) }; assert s.n == 4 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) ==
    [[:pass, ""], [:pass, ""]]
end

test "a `?` opens the result a quiet closure with a typed parameter gives back"
  text = unlines(
    [
      "fn held<T, R>(m: T, body: (T) -> R fails E) -> R fails E { body(m)? }",
      "fn five(m: u64) -> u64 fails { str } { held(m, { (x: u64) -> std.Result<u64, str> => .Ok(x + 1) })? }",
      "test \"opens\" { assert five(4)? == 5 }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "what a layer puts off runs when it is left, the last first, under the layers outside it"
  text = unlines(
    [
      "service Log { fn put(x: u64) }",
      "layer Kept(mut all: Vec<u64>): Log { fn put(x: u64) { all.push(x) } }",
      "layer Inner(k: u64): Log needs { Log } {",
      "  defer Log.put(k)",
      "  defer Log.put(k + 1)",
      "  fn put(x: u64) { Log.put(x * 10) }",
      "}",
      "layer Tell: Log { fn put(x: u64) { assert x == 7 || x == 8 || x == 30 } }",
      "test \"left\" { provide { Tell } { provide { Inner(7) } { Log.put(3) } } }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
  steps = cell([])
  note = (x) -> () -> cell_put(steps, append(cell_get(steps), [x]))
  yuketsu::miyaku::provided(
    yuketsu::miyaku::provider([], [], false, [note(:first), note(:last)]),
    note(:body)
  )
  assert cell_get(steps) == %i[body last first]
end

test "a store keeps what its own right side stored in the same value"
  text = unlines(
    [
      "struct S { st: u64, total: u64 }",
      "fn go(mut s: S, k: u64) { s.st = if k == 0 { s.total = 7; 1 } else { 2 } }",
      "test \"both\" {",
      "  let s = S { st: 0, total: 0 }",
      "  go(mut s, 0)",
      "  assert s.total == 7 && s.st == 1",
      "}"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "an arena is read and written by the number its id holds"
  text = unlines(
    [
      "struct std.arena.Arena<Id, T> { items: Vec<T> }",
      "struct Id { raw: u32 }",
      "struct Item { name: str, n: u64 }",
      "test \"by id\" {",
      "  let a: std.arena.Arena<Id, Item> = std.arena.Arena { items: [Item { name: \"a\", n: 1 }, Item { name: \"b\", n: 2 }] }",
      "  let second = Id { raw: 1 }",
      "  a[second].name = \"z\"",
      "  a[second].n += 5",
      "  assert a[second].name == \"z\" && a[second].n == 7 && a[Id { raw: 0 }].n == 1",
      "}"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "a failure written by its variant and fields is the one the function declares"
  text = unlines(
    [
      "enum p.Mine { Bad { why: str } }",
      "enum p.Other { Bad { why: u64 } }",
      "fn stop() fails { p.Mine } { fail .Bad { why: \"x\" } }",
      "test \"mine\" { assert (try stop()) is .Err(p.Mine.Bad { .. }) }"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end

test "a program that reads the nodes of a builder finds a quote's parts, each a node, and the quote after them"
  text = unlines(
    [
      "struct std.meta.Expr { id: u64 }",
      "struct std.meta.Def { id: u64 }",
      "struct std.meta.Ty { id: u64 }",
      "struct std.meta.CallArg { convention: std.meta.Convention, value: std.meta.Expr }",
      "enum std.meta.Convention { Read, Inout, Move }",
      "enum std.meta.ExprNode {",
      "  Call { callee: std.meta.Def, type_args: Vec<std.meta.Ty>, has_member: bool, member: str, args: Vec<std.meta.CallArg> },",
      "  Str { value: str }, Ast { ast: u64 }, Quoted { expr: std.meta.Expr, site: str }",
      "}",
      "struct std.meta.Builder { exprs: Vec<std.meta.ExprNode> }",
      "fn std.meta.push_expr(mut b: std.meta.Builder, node: std.meta.ExprNode) -> std.meta.Expr {",
      "  let id: u64 = b.exprs.len()",
      "  b.exprs.push(node)",
      "  std.meta.Expr { id }",
      "}",
      "fn twice(x: str) -> str { x }",
      "fn built(mut b: std.meta.Builder, word: str) -> std.meta.Expr { quote { twice($word) } }",
      "test \"flat\" {",
      "  let b = std.meta.Builder { exprs: [] }",
      "  let last = built(mut b, \"hi\")",
      "  assert last.id == 2 && b.exprs.len() == 3",
      "  assert b.exprs[0] is std.meta.ExprNode.Str { value: \"hi\" }",
      "  assert b.exprs[1] is std.meta.ExprNode.Call { has_member: false, .. }",
      "  assert b.exprs[2] is std.meta.ExprNode.Quoted { .. }",
      "}"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
  one_node = assoc(quiet, :run, assoc(quiet.run, :quotes, "whole"))
  assert map((o) -> o.state, ran(one_node, text, {})) == [:fail]
end

test "a derive on a service reads its operations and marks, and writes the layer that answers another service by it"
  text = unlines(
    [
      "struct std.meta.Expr { id: u64 }",
      "struct std.meta.Def { id: u64 }",
      "struct std.meta.Ty { id: u64 }",
      "struct std.meta.Type { n: u64 }",
      "enum std.meta.ExprNode { Str { value: str } }",
      "enum std.meta.PatNode { None }",
      "enum std.meta.OverflowMode { Default, Wrap }",
      "struct std.meta.ImplFn { name: str, overflow: std.meta.OverflowMode, body: std.meta.Expr }",
      "enum std.meta.AttrValue { Bool { value: bool }, Str { value: str } }",
      "struct std.meta.AttrArg { key: str, value: std.meta.AttrValue }",
      "struct std.meta.Attr { by: std.meta.Def, args: Vec<std.meta.AttrArg> }",
      "struct std.meta.FnSig { name: str }",
      "struct std.meta.OpSig { sig: std.meta.FnSig, suspends: bool, attrs: Vec<std.meta.Attr>, doc: str }",
      "enum std.meta.DefShape { Service { ops: Vec<std.meta.OpSig>, mounts: Vec<u64>, attrs: Vec<std.meta.Attr>, doc: str }, Other }",
      "struct std.meta.DefInfo { name: str, has_origin: bool, shape: std.meta.DefShape }",
      "struct std.meta.Schema { target: std.meta.Def, trait_def: std.meta.Def, defs: Vec<std.meta.DefInfo>, types: Vec<u64>, implemented: Vec<u64>, uses: Vec<std.meta.Def> }",
      "enum std.meta.Item { Layer { name: str, params: Vec<u64>, needs: Vec<std.meta.Ty>, ops: Vec<std.meta.ImplFn>, target: Option<std.meta.Def> } }",
      "enum std.meta.DerivePlan { Items { types: Vec<std.meta.Type>, pats: Vec<std.meta.PatNode>, exprs: Vec<std.meta.ExprNode>, items: Vec<std.meta.Item> } }",
      "struct Talk.Attrs { greeting: str }",
      "trait spoken {}",
      "service Out { fn say() -> str }",
      "@deriver(talk, attrs: Talk.Attrs, outputs: [\"layer {T}.Talk.Live\"], uses: [spoken, Out])",
      "trait Talk {}",
      "fn word(a: std.meta.Attr) -> str { match a.args[0].value { .Str { value } => value.clone(), _ => \"?\" } }",
      "fn talk(s: std.meta.Schema) -> std.meta.DerivePlan {",
      "  let .Service { ops, attrs, .. } = s.defs[s.target.id].shape else { return .Items { types: [], pats: [], exprs: [], items: [] } }",
      "  let marked: u64 = 0",
      "  for op in ops { for a in op.attrs { if a.by.id == s.uses[0].id { marked += 1 } } }",
      "  let own = [word(a) for a in attrs if a.by.id == s.trait_def.id]",
      "  let value: str = \"${own[0]} ${ops[0].sig.name} ${ops.len()} ${marked}\"",
      "  .Items {",
      "    types: [], pats: [], exprs: [std.meta.ExprNode.Str { value }],",
      "    items: [std.meta.Item.Layer {",
      "      name: \"Api.Talk.Live\", params: [], needs: [], target: .Some(s.uses[1]),",
      "      ops: [std.meta.ImplFn { name: \"say\", overflow: .Default, body: std.meta.Expr { id: 0 } }],",
      "    }],",
      "  }",
      "}",
      "@derive(Talk)",
      "@Talk(\"hi\")",
      "service Api { @spoken(a) fn index(a: u64) -> u64  fn other() -> u64 }",
      "test \"layer\" {",
      "  let said = provide { Api.Talk.Live } { Out.say() }",
      "  assert said == \"hi index 2 1\"",
      "}"
    ]
  )
  assert map((o) -> [o.state, o.why], ran(quiet, text, {})) == [[:pass, ""]]
end
