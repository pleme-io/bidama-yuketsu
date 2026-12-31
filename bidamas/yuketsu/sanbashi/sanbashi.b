@moduledoc """
sanbashi (桟橋, the pier where connections tie up): the sockets of the C library by their own names, in Darwin's numbers. A guest's socket is a number with nothing behind it until it is bound or connected; then blue's own connection, listener or datagram socket stands there.

    address_text([16, 2, 20480, 16777343, []]) #=> "127.0.0.1:80"
"""

use("kazu", %i[max sum])
use("moji", %i[after_last before_last])
use("retsu", [:first])
use("shinsuu", %i[parse_int to_hex])
use("tsugiki/nagare", [:missing])

use(
  "tsugiki/yado",
  %i[
    LATER
    TOO_LATE
    cut_off
    heard_from
    held
    in_sight
    keep
    line_of
    numbered
    taken
    there_now
    told_to
    wired
  ]
)

V4 = 2
V6 = 30
STREAM = 1
POST = 2
SOCKETS = 65535
WHOLE_WAIT = 75000
SOON = 1000

INVALID = 22
BAD_FILE = 9
PIPE = 32
IN_PROGRESS = 36
NO_SOCKET = 38
NO_PEER_SAID = 39
TOO_LONG = 40
NO_OPTION = 42
UNSUPPORTED = 45
NO_FAMILY = 47
CONNECTED = 56
UNCONNECTED = 57
TIMED_OUT = 60

REUSED = 512
BROAD = 32
ROOM_OUT = 4097
ROOM_IN = 4098
HEARD_IN = 4102
TOLD_IN = 4101
ONLY_SIX = [41, 27]

@doc """
KEPT: the options that hold here: an address used again at once, a port that others may share, no signal for a closed peer, a send to everyone, the room for what waits, which C lets a machine take as advice, a limit on a wait, IPv6 alone, no wait to fill a packet, and the wait to fill one, which here changes no byte.
"""
KEPT = [
  [SOCKETS, 4],
  [SOCKETS, REUSED],
  [SOCKETS, 4130],
  [SOCKETS, BROAD],
  [SOCKETS, ROOM_OUT],
  [SOCKETS, ROOM_IN],
  [SOCKETS, HEARD_IN],
  [SOCKETS, TOLD_IN],
  ONLY_SIX,
  [6, 1],
  [6, 4]
]

@doc """
opened_as: a new socket of a family and a kind, with nothing behind it.
"""
def opened_as(family, kind)
  if not member?(family, [V4, V6, LOCAL]) or [family, kind] == [LOCAL, POST]
    [NO_FAMILY, 0]
  elsif not member?(kind, [STREAM, POST])
    [UNSUPPORTED, 0]
  else
    [
      0,
      numbered(
        {
          path: "",
          can: [],
          at: 0,
          port: nil,
          waits: true,
          got: [],
          sock: {
            family:,
            kind:,
            state: :new,
            peer: nil,
            options: {},
            deaf: false
          }
        }
      )
    ]
  end
end

LOCAL = 1

@doc """
joined_pair: two sockets that are each other's other side, inside this program.

    joined_pair(2, 1) #=> [45, []]
"""
def joined_pair(family, kind)
  if family != LOCAL or kind != STREAM
    [UNSUPPORTED, []]
  else
    sock = {
      family:,
      kind:,
      state: :connected,
      peer: UNNAMED,
      options: {},
      deaf: false
    }
    [0, tsugiki::yado::paired(sock)]
  end
end

@doc """
UNNAMED: the address of a socket on this machine that has no path.
"""
UNNAMED = "unix:"

@doc """
swapped: a 16-bit number with its two bytes changed over, which is a port on its way to or from the network.

    swapped(80) #=> 20480
"""
def swapped(n)
  n % 256 * 256 + floor(n / 256)
end

def byte_of(n, i)
  floor(n / expt(256, i)) % 256
end

def bytes_sum(xs)
  reduce((a, b) -> a * 256 + b, 0, reverse(xs))
end

def anywhere(family)
  if family == V6
    "[::]:0"
  else
    "0.0.0.0:0"
  end
end

@doc """
raw_address: every byte of C's `sockaddr`, from its parts or from the bytes a guest wrote itself.

    take(8, raw_address([16, 2, 20480, 16777343, []])) #=> [16, 2, 0, 80, 127, 0, 0, 1]
"""
def raw_address(parts)
  if list?(parts[0])
    parts[0]
  else
    append(
      take(2, parts),
      append(word_bytes(parts[2], 2), append(word_bytes(parts[3], 4), parts[4]))
    )
  end
end

def family_of(parts)
  raw_address(parts)[1]
end

def path_in(parts)
  bytes = drop(2, raw_address(parts))
  ends = position(0, bytes)
  bytes_text(
    if ends < 0
      bytes
    else
      take(ends, bytes)
    end
  )
end

@doc """
address_text: the `host:port` in the parts of C's `sockaddr`, or `unix:/path` for a socket at a path.

    address_text([28, 30, 20480, 0, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]]) #=> "[0:0:0:0:0:0:0:1]:80"
    address_text([[7, 1, 47, 116, 109, 0, 0, 0]]) #=> "unix:/tm"
"""
def address_text(parts)
  if family_of(parts) == LOCAL
    "unix:#{path_in(parts)}"
  else
    numbered_text(parts, swapped(parts[2]))
  end
end

def numbered_text(parts, port)
  if parts[1] == V6
    groups = map(
      (i) -> to_hex(parts[4][i * 2] * 256 + parts[4][i * 2 + 1]),
      range(8)
    )
    "[#{join(groups, ":")}]:#{port}"
  else
    "#{join(map((i) -> byte_of(parts[3], i), range(4)), ".")}:#{port}"
  end
end

@doc """
address_parts: C's `sockaddr` for a `host:port`, with room for `room` bytes after the first eight.

    take(4, address_parts("127.0.0.1:80", 120)) #=> [16, 2, 20480, 16777343]
    path_in(address_parts("unix:/tmp/door", 120)) #=> "/tmp/door"
"""
def address_parts(text, room)
  if starts_with?(text, UNNAMED)
    path = drop(length(UNNAMED), text_bytes(text))
    bytes = append(path, zeros(max(0, room + 6 - length(path))))
    size = if path == []
      16
    else
      length(path) + 3
    end
    [
      size,
      LOCAL,
      bytes_sum(take(2, bytes)),
      bytes_sum(take(4, drop(2, bytes))),
      take(room, drop(6, bytes))
    ]
  else
    numbered_parts(before_last(text, ":"), text, room)
  end
end

def numbered_parts(host, text, room)
  port = swapped(to_int!(after_last(text, ":")))
  if starts_with?(host, "[")
    six = groups_of(replace(replace(host, "[", ""), "]", ""))
    bytes = append(
      reduce((a, g) -> append(a, [floor(g / 256), g % 256]), [], six),
      map((_) -> 0, range(room - 16))
    )
    [28, V6, port, 0, bytes]
  else
    [
      16,
      V4,
      port,
      bytes_sum(map(to_int!, split(host, "."))),
      map((_) -> 0, range(room))
    ]
  end
end

@doc """
groups_of: the eight numbers of an IPv6 address, the zeros that `::` leaves out among them.

    groups_of("fe80::1") #=> [65152, 0, 0, 0, 0, 0, 0, 1]
"""
def groups_of(host)
  sides = map(
    (s) -> map((g) -> parse_int(g, 16), filter((g) -> g != "", split(s, ":"))),
    split(first(split(host, "%")), "::")
  )
  if length(sides) == 1
    sides[0]
  else
    gap = 8 - length(sides[0]) - length(sides[1])
    append(sides[0], append(map((_) -> 0, range(gap)), sides[1]))
  end
end

def socket_at(fd)
  h = held(fd)
  if h != nil
    h[:sock]
  end
end

def missing_socket(fd)
  if held(fd).nil? and (fd < 0 or fd > 2)
    BAD_FILE
  else
    NO_SOCKET
  end
end

def noted(fd, *changes)
  h = held(fd)
  s = reduce((s, kv) -> assoc(s, kv[0], kv[1]), h.sock, changes)
  keep(fd, assoc(h, :sock, s))
end

def standing(fd, wire, state)
  keep(fd, assoc(held(fd), :wire, wire))
  noted(fd, [:state, state])
end

def placed_at(fd, text)
  s = socket_at(fd)
  r = wired(
    fn()
      if s.kind == POST
        udp_open(text)
      else
        tcp_listen(text)
      end
    end
  )
  if r[0] == 0
    standing(fd, r[1], :bound)
  end
  r[0]
end

def bound(fd, parts)
  s = socket_at(fd)
  if s.nil?
    missing_socket(fd)
  elsif family_of(parts) != s.family
    NO_FAMILY
  elsif s.state != :new
    INVALID
  elsif s.family == V6 and
      bytes_sum(option_at(fd, ONLY_SIX[0], ONLY_SIX[1])[1]) != 0 and
      sum(parts[4]) == 0
    missing("a socket at every IPv6 address that must not hear IPv4")
  else
    placed_at(fd, address_text(parts))
  end
end

def listening_at(fd)
  s = socket_at(fd)
  if s.nil?
    missing_socket(fd)
  elsif s.kind == POST
    UNSUPPORTED
  elsif s.state == :connected
    INVALID
  else
    code = if s.state == :new and s.family == LOCAL
      INVALID
    elsif s.state == :new
      placed_at(fd, anywhere(s.family))
    else
      0
    end
    if code == 0
      noted(fd, %i[state listening])
    end
    code
  end
end

@doc """
met: the next connection that waits at a listener, with the address it came from; `LATER` when there is none.
"""
def met(fd)
  s = socket_at(fd)
  if s.nil?
    [missing_socket(fd), 0, nil]
  elsif s.state != :listening
    [INVALID, 0, nil]
  else
    r = taken(fd)
    if r[0] != 0
      [r[0], 0, nil]
    else
      there = net_ends(held(r[1]).wire).there
      row = assoc(s, :state, :connected)
      keep(r[1], assoc(held(r[1]), :sock, assoc(row, :peer, there)))
      [0, r[1], there]
    end
  end
end

def reached(fd, parts)
  s = socket_at(fd)
  if s.nil?
    missing_socket(fd)
  elsif family_of(parts) != s.family
    NO_FAMILY
  elsif s.kind == POST
    code = if s.state == :new
      placed_at(fd, anywhere(s.family))
    else
      0
    end
    if code == 0
      noted(fd, [:peer, address_text(parts)])
    end
    code
  elsif s.state == :connected
    CONNECTED
  elsif s.state != :new
    UNSUPPORTED
  else
    there = address_text(parts)
    ms = if held(fd).waits
      WHOLE_WAIT
    else
      SOON
    end
    r = wired(() -> tcp_connect(there, ms))
    if r[0] == 0
      standing(fd, r[1], :connected)
      noted(fd, [:peer, there])
      0
    elsif r[0] == TOO_LATE
      TIMED_OUT
    else
      r[0]
    end
  end
end

@doc """
joined?: whether a socket's other side is in this program, with no wire between them.
"""
def joined?(fd)
  held(fd)[:lines] != nil
end

@doc """
other_process: which process is at the other side of a socket on this machine, where that is known: `me` for a joined pair, 0 once the other side has closed.
"""
def other_process(fd, me)
  s = socket_at(fd)
  if s.nil?
    [missing_socket(fd), 0]
  elsif s.family != LOCAL
    [INVALID, 0]
  elsif s.state != :connected
    [UNCONNECTED, 0]
  elsif not joined?(fd)
    missing("which process is at the other side of a socket with a path")
  elsif cell_get(line_of(held(fd), true)).reads == 0
    [UNCONNECTED, 0]
  else
    [0, me]
  end
end

@doc """
end_named: the address of this side of a socket, or of the other side when `far`.
"""
def end_named(fd, far)
  s = socket_at(fd)
  if s.nil?
    [missing_socket(fd), nil]
  elsif far and s.peer.nil?
    [UNCONNECTED, nil]
  elsif far
    [0, s.peer]
  elsif s.family == LOCAL and (s.state == :new or joined?(fd))
    [0, UNNAMED]
  elsif s.state == :new
    [0, anywhere(s.family)]
  else
    [0, net_ends(held(fd).wire).here]
  end
end

@doc """
half_shut: C's `shutdown`: no more to read for 0, no more to write for 1, neither for 2.
"""
def half_shut(fd, how)
  s = socket_at(fd)
  if s.nil?
    missing_socket(fd)
  elsif not member?(how, [0, 1, 2])
    INVALID
  elsif s.state != :connected
    UNCONNECTED
  else
    if how != 1
      noted(fd, [:deaf, true])
    end
    if joined?(fd)
      if how != 1
        cut_off(fd, false)
      end
      if how != 0
        cut_off(fd, true)
      end
      0
    elsif how != 0
      wired(() -> tcp_close(held(fd).wire, :write))[0]
    else
      0
    end
  end
end

def option_put(fd, level, name, bytes)
  s = socket_at(fd)
  if s.nil?
    missing_socket(fd)
  elsif not member?([level, name], KEPT)
    NO_OPTION
  elsif [level, name] == ONLY_SIX and (s.family != V6 or s.state != :new)
    INVALID
  else
    noted(fd, [:options, assoc(s.options, "#{level}:#{name}", bytes)])
    0
  end
end

@doc """
option_at: the bytes of an option, as C writes them.
"""
def option_at(fd, level, name)
  s = socket_at(fd)
  if s.nil?
    [missing_socket(fd), []]
  elsif level == SOCKETS and name == 4103
    [0, word_bytes(0, 4)]
  elsif level == SOCKETS and name == 4104
    [0, word_bytes(s.kind, 4)]
  elsif [level, name] == TOLD_OF_TCP
    tcp_state(s)
  elsif member?([level, name], KEPT)
    [
      0,
      get(s.options, "#{level}:#{name}") or
        zeros(
          if name == HEARD_IN or name == TOLD_IN
            16
          else
            4
          end
        )
    ]
  else
    [NO_OPTION, []]
  end
end

@doc """
TOLD_OF_TCP: Darwin's `TCP_CONNECTION_INFO`, whose first byte is the state of the connection. It is how a guest there learns that a socket listens.
"""
TOLD_OF_TCP = [6, 262]

NOT_OF_THIS_KIND = 102

def tcp_state(s)
  if s.family == LOCAL
    [NOT_OF_THIS_KIND, []]
  elsif s.kind != STREAM
    [INVALID, []]
  else
    [0, word_bytes(get({listening: 1, connected: 4}, s.state) or 0, 4)]
  end
end

def zeros(n)
  map((_) -> 0, range(n))
end

@doc """
word_bytes: a whole number as `width` bytes, the lowest first.

    word_bytes(258, 4) #=> [2, 1, 0, 0]
"""
def word_bytes(n, width)
  map((i) -> byte_of(n, i), range(width))
end

@doc """
limit_of: how many milliseconds a socket's own option lets a read wait, or a write when `out`; nil when it says nothing.
"""
def limit_of(fd, out)
  s = socket_at(fd)
  bytes = if s != nil
    get(
      s.options,
      if out
        "#{SOCKETS}:#{TOLD_IN}"
      else
        "#{SOCKETS}:#{HEARD_IN}"
      end
    )
  end
  if bytes != nil
    us = bytes_sum(take(8, bytes)) * 1_000_000 +
      bytes_sum(take(4, drop(8, bytes)))
    if us > 0
      max(1, floor(us / 1000))
    end
  end
end

@doc """
told: bytes for the other side: a part of them on a connection, one whole datagram on the other kind, to `there` or to the peer it was given.
"""
def told(fd, bytes, there)
  s = socket_at(fd)
  if s.nil?
    [missing_socket(fd), 0]
  elsif s.kind == STREAM
    if s.state == :connected
      told_to(fd, bytes)
    else
      [UNCONNECTED, 0]
    end
  elsif there.nil? and s.peer.nil?
    [NO_PEER_SAID, 0]
  else
    code = if s.state == :new
      placed_at(fd, anywhere(s.family))
    else
      0
    end
    if code != 0
      [code, 0]
    else
      r = wired(() -> udp_send(held(fd).wire, bytes, there or s.peer))
      if r[0] != 0
        [r[0], 0]
      elsif r[1]
        [0, length(bytes)]
      else
        [LATER, 0]
      end
    end
  end
end

@doc """
heard_by: at most `n` bytes for a socket, with the address they came from. What a datagram holds past `n` is lost, as C says, unless this is only a `look`.
"""
def heard_by(fd, n, look)
  s = socket_at(fd)
  if s.nil?
    [missing_socket(fd), [], nil]
  elsif s.kind == POST
    if s.state == :new
      [LATER, [], nil]
    else
      post_heard(fd, s, n, look)
    end
  elsif s.state != :connected
    [UNCONNECTED, [], nil]
  elsif s.deaf
    [0, [], s.peer]
  elsif look
    [there_now(fd)[0], in_sight(fd, n), s.peer]
  else
    r = heard_from(fd, n)
    [r[0], r[1], s.peer]
  end
end

def post_heard(fd, s, n, look)
  r = wired(
    fn()
      if look
        udp_read(held(fd).wire, :peek)
      else
        udp_read(held(fd).wire)
      end
    end
  )
  if r[0] != 0
    [r[0], [], nil]
  elsif r[1].nil?
    [LATER, [], nil]
  elsif s.peer != nil and same_end?(s.peer, r[1][1]) == false
    if look
      udp_read(held(fd).wire)
    end
    post_heard(fd, s, n, look)
  else
    [0, take(n, r[1][0]), r[1][1]]
  end
end

@doc """
same_end?: whether two spellings name one address.

    same_end?("[0:0:0:0:0:0:0:1]:80", "[::1]:80") #=> true
"""
def same_end?(a, b)
  address_parts(a, 16) == address_parts(b, 16)
end

HERE = "127.0.0.1:0"

def soon(fd, out)
  tsugiki::yado::rested(fd, out, 2000)
end

test "two sockets meet, talk, and one side ends", {
  kind: :integration,
  allow: [:network]
}
  l = opened_as(V4, STREAM)[1]
  assert met(l) == [INVALID, 0, nil]
  assert bound(l, address_parts(HERE, 120)) == 0
  assert bound(l, address_parts(HERE, 120)) == INVALID
  assert listening_at(l) == 0
  assert met(l)[0] == LATER
  at = address_parts(end_named(l, false)[1], 120)
  c = opened_as(V4, STREAM)[1]
  assert told(c, [1], nil) == [UNCONNECTED, 0]
  assert end_named(c, true) == [UNCONNECTED, nil]
  assert reached(c, at) == 0
  assert reached(c, at) == CONNECTED
  soon(l, false)
  m = met(l)
  assert m[0] == 0 and m[2] == end_named(c, false)[1]
  assert end_named(m[1], true)[1] == m[2]
  assert told(c, [7, 8, 9], nil) == [0, 3]
  soon(m[1], false)
  assert heard_by(m[1], 2, true)[1] == [7, 8]
  assert heard_by(m[1], 2, false)[1] == [7, 8]
  assert heard_by(m[1], 9, false)[1] == [9]
  assert half_shut(c, 1) == 0
  soon(m[1], false)
  assert take(2, heard_by(m[1], 9, false)) == [0, []]
  map(tsugiki::yado::shut, [l, c, m[1]])
end

test "a datagram comes whole, is cut to the room there is, and says who sent it", {
  kind: :integration,
  allow: [:network]
}
  a = opened_as(V4, POST)[1]
  b = opened_as(V4, POST)[1]
  assert told(a, [1], nil) == [NO_PEER_SAID, 0]
  assert bound(b, address_parts(HERE, 120)) == 0
  assert heard_by(b, 9, false)[0] == LATER
  assert listening_at(b) == UNSUPPORTED
  there = end_named(b, false)[1]
  assert told(a, [1, 2, 3], there) == [0, 3]
  soon(b, false)
  assert heard_by(b, 9, true)[1] == [1, 2, 3]
  assert heard_by(b, 2, false)[1] == [1, 2]
  assert heard_by(b, 9, false)[0] == LATER
  assert reached(a, address_parts(there, 120)) == 0
  assert told(a, [], nil) == [0, 0]
  soon(b, false)
  assert take(2, heard_by(b, 9, false)) == [0, []]
  map(tsugiki::yado::shut, [a, b])
end

test "a number that is no socket, and an option that does not hold here, are refused"
  assert bound(999, address_parts(HERE, 120)) == BAD_FILE
  assert bound(1, address_parts(HERE, 120)) == NO_SOCKET
  assert opened_as(9, STREAM) == [NO_FAMILY, 0]
  assert opened_as(LOCAL, POST) == [NO_FAMILY, 0]
  s = opened_as(V6, STREAM)[1]
  assert bound(s, address_parts(HERE, 120)) == NO_FAMILY
  assert option_put(s, SOCKETS, 4, word_bytes(1, 4)) == 0
  assert option_at(s, SOCKETS, 4) == [0, [1, 0, 0, 0]]
  assert option_at(s, SOCKETS, 4104) == [0, [STREAM, 0, 0, 0]]
  assert option_put(s, SOCKETS, 4100, word_bytes(1, 4)) == NO_OPTION
  assert option_put(s, 41, 27, word_bytes(1, 4)) == 0
  four = opened_as(V4, STREAM)[1]
  assert option_put(four, 41, 27, word_bytes(1, 4)) == INVALID
  assert limit_of(s, false).nil?
  assert length(option_at(s, SOCKETS, HEARD_IN)[1]) == 16
  half = append(word_bytes(0, 8), word_bytes(500_000, 8))
  assert option_put(s, SOCKETS, HEARD_IN, half) == 0
  assert limit_of(s, false) == 500
  assert limit_of(s, true).nil?
  assert option_at(s, SOCKETS, HEARD_IN) == [0, half]
  assert end_named(s, false) == [0, "[::]:0"]
end

test "a joined pair talks both ways, is looked at without loss, and ends one way at a time"
  r = joined_pair(LOCAL, STREAM)
  assert r[0] == 0
  a = r[1][0]
  b = r[1][1]
  assert told(a, [1, 2, 3], nil) == [0, 3]
  assert heard_by(b, 2, true) == [0, [1, 2], UNNAMED]
  assert heard_by(b, 8, false) == [0, [1, 2, 3], UNNAMED]
  assert end_named(a, true) == [0, UNNAMED]
  assert take(2, address_parts(UNNAMED, 16)) == [16, LOCAL]
  assert other_process(a, 7) == [0, 7]
  assert half_shut(a, 1) == 0
  assert told(a, [1], nil)[0] == PIPE
  assert heard_by(b, 8, false) == [0, [], UNNAMED]
  assert told(b, [9], nil) == [0, 1]
  assert heard_by(a, 8, false) == [0, [9], UNNAMED]
  assert map(tsugiki::yado::shut, r[1]) == [0, 0]
end

test "a socket at a path is bound, met and named as C names it", {
  kind: :integration,
  allow: %i[filesystem network]
}
  path = path_join(temp_dir("sanbashi"), "door")
  at = address_parts("unix:#{path}", 120)
  assert at[0] == length(path) + 3 and at[1] == LOCAL
  l = opened_as(LOCAL, STREAM)[1]
  assert end_named(l, false) == [0, UNNAMED]
  assert listening_at(l) == INVALID
  assert other_process(l, 7) == [UNCONNECTED, 0]
  assert bound(l, at) == 0
  assert listening_at(l) == 0
  assert end_named(l, false) == [0, "unix:#{path}"]
  again = opened_as(LOCAL, STREAM)[1]
  assert bound(again, at) == 48
  c = opened_as(LOCAL, STREAM)[1]
  assert reached(c, [raw_address(at)]) == 0
  assert end_named(c, true) == [0, "unix:#{path}"]
  soon(l, false)
  m = met(l)
  assert take(1, m) == [0] and m[2] == UNNAMED
  assert told(c, [4, 5], nil) == [0, 2]
  soon(m[1], false)
  assert heard_by(m[1], 9, false)[1] == [4, 5]
  assert (other_process(c, 7) rescue :unknown) == :unknown
  assert half_shut(c, 1) == 0
  soon(m[1], false)
  assert take(2, heard_by(m[1], 9, false)) == [0, []]
  gone = opened_as(LOCAL, STREAM)[1]
  assert reached(gone, address_parts("unix:#{path}-not", 120)) == 2
  map(tsugiki::yado::shut, [l, again, c, m[1], gone])
end

test "a path ends at its zero, or where its field ends when it fills the field"
  path = append([47], map((_) -> 97, range(103)))
  assert length(path) == 104
  assert path_in([append([106, 1], path)]) == bytes_text(path)
  assert path_in([append([106, 1], take(3, path), [0, 98, 98])]) == "/aa"
  assert path_in([[2, 1]]) == ""
end

test "a socket says whether it listens in the words Darwin has for each kind"
  state = (fd) -> option_at(fd, TOLD_OF_TCP[0], TOLD_OF_TCP[1])
  made_as = (family, kind) -> opened_as(family, kind)[1]
  tcp = made_as(V4, STREAM)
  assert state(tcp) == [0, [0, 0, 0, 0]]
  noted(tcp, %i[state listening])
  assert state(tcp) == [0, [1, 0, 0, 0]]
  noted(tcp, %i[state connected])
  assert state(tcp) == [0, [4, 0, 0, 0]]
  assert state(made_as(V4, POST)) == [INVALID, []]
  assert state(made_as(LOCAL, STREAM)) == [NOT_OF_THIS_KIND, []]
  assert state(-1) == [missing_socket(-1), []]
end

test "an address goes to C's form and back"
  map(
    (t) -> assert address_text(address_parts(t, 120)) == t,
    ["127.0.0.1:80", "10.2.3.255:65535", "[fe80:0:0:0:0:0:0:1]:443"]
  )
  assert groups_of("::") == [0, 0, 0, 0, 0, 0, 0, 0]
end
