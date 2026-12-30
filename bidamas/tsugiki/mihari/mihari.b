@moduledoc """
mihari (見張り, a lookout): one place that watches many open numbers, a clock and a program's own calls, and says which are ready. Every kernel has one under its own name, `kqueue` or `epoll`; the guest's words for it come down to these.

    changed(99, {on: 4, what: :reads, how: :add}) #=> 9
"""

use(
  "tsugiki/yado",
  %i[BAD_FILE NOT_FOUND ended? held keep numbered open_numbers rested there_now]
)

@doc """
lookout: a new lookout that watches nothing.
"""
def lookout()
  numbered({path: "", can: [], at: 0, watched: {}})
end

def watches(fd)
  h = held(fd)
  if h != nil
    h[:watched]
  end
end

def put_watches(fd, ws)
  keep(fd, assoc(held(fd), :watched, ws))
end

def key_of(w)
  "#{w.what} #{w.on} #{to_s(w[:apart])}"
end

@doc """
changed: change what a lookout watches, and answer a system error number, 0 for none. `on` is the open number, or a name for a clock or a call; `what` is `:reads`, `:writes`, `:clock`, `:call` or `:sign`; `how` is `:add`, `:drop`, `:rest`, `:wake` or `:ring`. A watch with `once` goes when it has fired, one with `edge` fires again only after something new, and `apart` tells two watches of one number from each other.
"""
def changed(fd, w)
  ws = watches(fd)
  key = key_of(w)
  old = if ws != nil
    get(ws, key)
  end
  if ws.nil? or
      w.how == :add and member?(w.what, %i[reads writes]) and held(w.on).nil?
    BAD_FILE
  elsif w.how != :add and old.nil?
    NOT_FOUND
  else
    put_watches(
      fd,
      if w.how == :add
        rung = old != nil and old.rung
        assoc(
          ws,
          key,
          {
            every: 0,
            once: false,
            edge: false,
            **w,
            awake: true,
            count: 0,
            rung:,
            since: now_ns,
            seen: nil
          }
        )
      elsif w.how == :drop
        dissoc(ws, key)
      elsif w.how == :ring
        assoc(ws, key, {**old, rung: true, seen: nil})
      else
        assoc(ws, key, {**old, awake: w.how == :wake, seen: nil})
      end
    )
    0
  end
end

@doc """
signed: tell every lookout that watches the sign `on` that it was given once more.
"""
def signed(on)
  map(
    fn(fd)
      ws = watches(fd) or {}
      key = key_of({what: :sign, on:})
      w = get(ws, key)
      if w != nil
        put_watches(fd, assoc(ws, key, assoc(w, :count, w.count + 1)))
      end
    end,
    open_numbers
  )
  nil
end

@doc """
state_of: what a watch sees now: how much there is and whether the other side has ended, or nil when it is not ready.
"""
def state_of(w)
  if w.what == :call
    if w.rung
      {size: 0, over: false}
    end
  elsif w.what == :sign
    if w.count > 0
      {size: w.count, over: false}
    end
  elsif w.what == :clock
    turns = if w.every <= 0
      1
    else
      floor((now_ns - w.since) / w.every)
    end
    if turns > 0
      {size: turns, over: false}
    end
  elsif held(w.on) != nil and rested(w.on, w.what == :writes, 0)
    {
      size: if w.what == :writes
        0
      else
        there_now(w.on)[1]
      end,
      over: ended?(w.on, w.what == :writes)
    }
  end
end

@doc """
ready: the watches that would fire now, each with what it sees, without marking them as told.
"""
def ready(fd)
  filter(
    (w) -> w.state != nil and not (w.edge and w.state == w.seen),
    map(
      (kv) -> assoc(kv[1], :state, state_of(kv[1])),
      filter((kv) -> kv[1].awake, map_entries(watches(fd) or {}))
    )
  )
end

@doc """
told: the first `n` watches that are ready, marked as told: a `once` watch is gone, an `edge` watch waits for something new, and a clock starts its next turn.
"""
def told(fd, n)
  quieted(fd)
  out = take(n, ready(fd))
  put_watches(
    fd,
    reduce(
      fn(ws, w)
        if w.once
          dissoc(ws, key_of(w))
        elsif w.what == :sign
          assoc(ws, key_of(w), assoc(dissoc(w, :state), :count, 0))
        elsif w.what == :clock
          assoc(
            ws,
            key_of(w),
            assoc(dissoc(w, :state), :since, w.since + w.state.size * w.every)
          )
        else
          assoc(
            ws,
            key_of(w),
            {**dissoc(w, :state), rung: w.rung and not w.edge, seen: w.state}
          )
        end
      end,
      watches(fd) or {},
      out
    )
  )
  out
end

def quieted(fd)
  ws = watches(fd) or {}
  put_watches(
    fd,
    reduce(
      fn(acc, kv)
        assoc(
          acc,
          kv[0],
          if kv[1].seen != nil and state_of(kv[1]).nil?
            assoc(kv[1], :seen, nil)
          else
            kv[1]
          end
        )
      end,
      {},
      map_entries(ws)
    )
  )
end

test "a lookout says which end of a pipe is ready", {
  kind: :integration,
  allow: [:network]
}
  l = lookout
  p = tsugiki::yado::piped
  assert told(l, 8) == []
  assert changed(l, {on: p[0], what: :reads, how: :add}) == 0
  assert ready(l) == []
  tsugiki::yado::told_to(p[1], [1, 2])
  assert map((w) -> [w.on, w.state.size, w.state.over], told(l, 8)) ==
    [[p[0], 2, false]]
  assert length(told(l, 8)) == 1
  assert changed(l, {on: p[0], what: :reads, how: :rest}) == 0
  assert told(l, 8) == []
  assert changed(l, {on: p[0], what: :reads, how: :wake}) == 0
  tsugiki::yado::shut(p[1])
  assert told(l, 8)[0].state.over
  assert changed(l, {on: p[0], what: :reads, how: :drop}) == 0
  assert changed(l, {on: p[0], what: :reads, how: :drop}) == NOT_FOUND
  assert changed(l, {on: 9999, what: :reads, how: :add}) == BAD_FILE
end

test "an edge watch fires once for each new thing, and a once watch only once"
  l = lookout
  p = tsugiki::yado::piped
  changed(l, {on: p[0], what: :reads, how: :add, edge: true})
  tsugiki::yado::told_to(p[1], [1])
  assert length(told(l, 8)) == 1
  assert told(l, 8) == []
  tsugiki::yado::heard_from(p[0], 1)
  assert told(l, 8) == []
  tsugiki::yado::told_to(p[1], [1])
  assert length(told(l, 8)) == 1
  changed(l, {on: p[1], what: :writes, how: :add, once: true})
  assert length(told(l, 8)) == 1
  assert told(l, 8) == []
end

test "a sign given twice is told once, with its count"
  l = lookout
  changed(l, {on: 30, what: :sign, how: :add})
  signed(31)
  assert told(l, 8) == []
  signed(30)
  signed(30)
  assert map((w) -> w.state.size, told(l, 8)) == [2]
  assert told(l, 8) == []
end

test "a call rings and a clock turns"
  l = lookout
  changed(l, {on: 7, what: :call, how: :add, edge: true})
  assert told(l, 8) == []
  changed(l, {on: 7, what: :call, how: :ring})
  assert length(told(l, 8)) == 1
  assert told(l, 8) == []
  changed(l, {on: 7, what: :call, how: :ring})
  told(l, 8)
  changed(l, {on: 7, what: :call, how: :ring})
  assert length(told(l, 8)) == 1
  changed(l, {on: 1, what: :clock, how: :add, every: 1_000_000})
  sleep_ms(3)
  assert told(l, 8)[0].state.size > 1
end
