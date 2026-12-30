@moduledoc """
kurai (位, a position): how close a program runs to its own language. Each axis holds one position at a time. A program starts from blue's defaults or from the profile of a language, and may set one axis by itself.

    positions({}, "blue", {}).at.numbers #=> "vm"
"""

use("junjo", [:sort])
use("moji", [:after_first])
use("retsu", [:first])

@doc """
AXES: each axis with blue's default first, then the positions a language may ask for, and the ones that are built.

    first(AXES.memory.all) #=> "values"
"""
AXES = {
  numbers: {all: %w[vm native], built: %w[vm native]},
  memory: {all: %w[values addressed], built: %w[values addressed]},
  tasks: {all: %w[turns processes], built: ["turns"]},
  text: {all: %w[utf8 bytes], built: %w[utf8 bytes]}
}

def axes()
  map(first, map_entries(AXES))
end

def listed(names)
  join(map((n) -> "`#{n}`", names), ", ")
end

@doc """
allowed: a position of an axis, or a refusal that lists the ones there are.

    allowed(:tasks, "turns") #=> "turns"
"""
def allowed(axis, want)
  if not member?(want, get(AXES, axis).all)
    raise(
      :bad_option,
      "`#{axis}` is one of #{listed(get(AXES, axis).all)}, not `#{want}`"
    )
  end
  want
end

@doc """
asked_for: a position that a setting named by itself, which must be built.

    asked_for(:tasks, "turns") #=> "turns"
"""
def asked_for(axis, want)
  allowed(axis, want)
  if not member?(want, get(AXES, axis).built)
    raise(:bad_option, "`#{axis}: #{want}` is not built yet")
  end
  want
end

@doc """
positions: the position each axis holds, from the profile named `like` and the axes set by hand, which win. An axis whose profile names a position that is not built keeps blue's default and is listed under `short`.

    positions({tiny: {tasks: "processes"}}, "tiny", {}).short #=> [:tasks]
"""
def positions(profiles, like, own)
  row = find(map_entries(profiles), (kv) -> to_s(kv[0]) == like)
  if row.nil? and like != "blue"
    raise(
      :bad_option,
      "`like` is one of #{listed(cons("blue", map((kv) -> to_s(kv[0]), map_entries(profiles))))}, not `#{like}`"
    )
  end
  profile = if row.nil?
    {}
  else
    row[1]
  end
  rows = map((a) -> held(a, get(profile, a), get(own, a)), axes)
  {
    at: reduce((m, r) -> assoc(m, r.axis, r.at), {}, rows),
    short: map((r) -> r.axis, filter((r) -> r.short, rows))
  }
end

def held(axis, want, own)
  default = get(AXES, axis).all[0]
  if own != nil
    {axis:, at: asked_for(axis, own), short: false}
  elsif want.nil?
    {axis:, at: default, short: false}
  elsif member?(allowed(axis, want), get(AXES, axis).built)
    {axis:, at: want, short: false}
  else
    {axis:, at: default, short: true}
  end
end

@doc """
fitting: the layer files of a folder that fit a run, in order. A file `at/AXIS/POSITION` holds only when that axis is at that position; every other file always holds.

    fitting(["l/a.x", "l/at/tasks/turns.x"], "l", {tasks: "processes"}) #=> ["l/a.x"]
"""
def fitting(files, root, at)
  sort(filter((p) -> fits?(split(after_first(p, "#{root}/"), "/"), at), files))
end

def fits?(parts, at)
  if parts[0] != "at"
    true
  else
    axis = find(axes, (a) -> to_s(a) == parts[1])
    if axis.nil? or length(parts) != 3
      raise(
        :bad_option,
        "a layer under `at` is `at/AXIS/POSITION`, with an axis of #{listed(map(to_s, axes))}, not `#{join(parts, "/")}`"
      )
    end
    allowed(axis, split(parts[2], ".")[0]) == get(at, axis)
  end
end

@doc """
layers: the layer files that `path` names for a run: the file itself, or those of the folder that fit where the run stands.

    layers("one.x", ".x", {}) #=> ["one.x"]
"""
def layers(path, ending, at)
  if ends_with?(path, ending)
    [path]
  else
    fitting(filter((p) -> ends_with?(p, ending), walk_dir(path)), path, at)
  end
end

def refusal(f)
  f()
  nil
rescue e
  [e.kind, e.message]
end

test "nothing asked is blue's own defaults, one per axis"
  out = positions({}, "blue", {})
  assert out.at ==
    {numbers: "vm", memory: "values", tasks: "turns", text: "utf8"}
  assert out.short == []
end

test "an axis set by hand wins over the profile"
  profiles = {tiny: {tasks: "processes"}}
  assert positions(profiles, "tiny", {tasks: "turns"}).short == []
  assert positions(profiles, "tiny", {}).short == [:tasks]
end

test "a wrong name is refused with the ones there are"
  assert refusal(() -> positions({}, "cobol", {})) ==
    [:bad_option, "`like` is one of `blue`, not `cobol`"]
  assert refusal(() -> positions({}, "blue", {tasks: "threads"})) ==
    [:bad_option, "`tasks` is one of `turns`, `processes`, not `threads`"]
  assert refusal(() -> positions({}, "blue", {tasks: "processes"})) ==
    [:bad_option, "`tasks: processes` is not built yet"]
end

test "a layer of one position holds only there, and a wrong place is refused"
  files = %w[l/b.x l/at/memory/values.x l/at/memory/addressed.x l/a.x]
  assert fitting(files, "l", {memory: "values"}) ==
    %w[l/a.x l/at/memory/values.x l/b.x]
  assert fitting(files, "l", {memory: "addressed"}) ==
    %w[l/a.x l/at/memory/addressed.x l/b.x]
  assert fitting([], "l", {}) == []
  assert refusal(() -> fitting(["l/at/heap/on.x"], "l", {}))[0] == :bad_option
  assert refusal(() -> fitting(["l/at/memory/heap.x"], "l", {}))[1] ==
    "`memory` is one of `values`, `addressed`, not `heap`"
end

test "each axis starts at a built position"
  assert filter(
    (a) -> not member?(get(AXES, a).all[0], get(AXES, a).built),
    axes
  ) == []
  assert allowed(:tasks, "turns") == "turns"
  assert asked_for(:tasks, "turns") == "turns"
end
