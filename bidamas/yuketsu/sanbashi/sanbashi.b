@moduledoc """
sanbashi (桟橋, the pier where connections tie up): the sockets of the C library by their own names, in Darwin's numbers. A guest's socket is a number with nothing behind it until it is bound or connected; then blue's own connection, listener or datagram socket stands there.

    address_text([16, 2, 20480, 16777343, []]) #=> "127.0.0.1:80"
"""

use("moji", %i[after_last before_last])
use("retsu", [:first])
use("shinsuu", %i[parse_int to_hex])

use(
  "tsugiki/yado",
  %i[LATER TOO_LATE heard_from held keep numbered taken there_now told_to wired]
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

@doc """
KEPT: the options that hold here: an address used again at once, no signal for a closed peer, and no wait to fill a packet.
"""
KEPT = [[SOCKETS, 4], [SOCKETS, 4130], [6, 1]]

@doc """
opened_as: a new socket of a family and a kind, with nothing behind it.
"""
def opened_as(family, kind)
  if not member?(family, [V4, V6])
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
address_text: the `host:port` in the parts of C's `sockaddr`.

    address_text([28, 30, 20480, 0, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]]) #=> "[0:0:0:0:0:0:0:1]:80"
"""
def address_text(parts)
  port = swapped(parts[2])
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
"""
def address_parts(text, room)
  host = before_last(text, ":")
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
  elsif parts[1] != s.family
    NO_FAMILY
  elsif s.state != :new
    INVALID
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
    code = if s.state == :new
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
  elsif parts[1] != s.family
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
    if how != 0
      wired(() -> tcp_close(held(fd).wire, :write))[0]
    else
      0
    end
  end
end

def option_put(fd, level, name, value)
  s = socket_at(fd)
  if s.nil?
    missing_socket(fd)
  elsif member?([level, name], KEPT)
    noted(fd, [:options, assoc(s.options, "#{level}:#{name}", value)])
    0
  else
    NO_OPTION
  end
end

def option_at(fd, level, name)
  s = socket_at(fd)
  if s.nil?
    [missing_socket(fd), 0]
  elsif level == SOCKETS and name == 4103
    [0, 0]
  elsif level == SOCKETS and name == 4104
    [0, s.kind]
  elsif member?([level, name], KEPT)
    [0, get(s.options, "#{level}:#{name}") or 0]
  else
    [NO_OPTION, 0]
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
    r = there_now(fd)
    [r[0], take(n, held(fd).got), s.peer]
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
  assert opened_as(1, STREAM) == [NO_FAMILY, 0]
  s = opened_as(V6, STREAM)[1]
  assert bound(s, address_parts(HERE, 120)) == NO_FAMILY
  assert option_put(s, SOCKETS, 4, 1) == 0
  assert option_at(s, SOCKETS, 4) == [0, 1]
  assert option_at(s, SOCKETS, 4104) == [0, STREAM]
  assert option_put(s, SOCKETS, 32, 1) == NO_OPTION
  assert end_named(s, false) == [0, "[::]:0"]
end

test "an address goes to C's form and back"
  map(
    (t) -> assert address_text(address_parts(t, 120)) == t,
    ["127.0.0.1:80", "10.2.3.255:65535", "[fe80:0:0:0:0:0:0:1]:443"]
  )
  assert groups_of("::") == [0, 0, 0, 0, 0, 0, 0, 0]
end
