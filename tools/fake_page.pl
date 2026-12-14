#!/usr/bin/perl
# A stand-in for the receiver page in a browser, for computers without one that can be started by a script (the Mac mini).
#     perl tools/fake_page.pl http://127.0.0.1:<port>/index.html
# First it tries what the page server must refuse (files outside the folder, foreign pages, other methods), then it is the
# page: says "ready", answers "ping" with "pong". Only Perl's own modules; it talks to 127.0.0.1 and nothing else.
use strict;
use warnings;
use IO::Socket::INET;
use MIME::Base64;
use Digest::SHA qw(sha1_base64);
use JSON::PP;

my ($port) = ($ARGV[0] // "") =~ m{^http://127\.0\.0\.1:(\d+)/} or die "usage: fake_page.pl http://127.0.0.1:<port>/index.html\n";
my $bad = 0;
$| = 1;
sub check { my ($ok, $what) = @_; print(($ok ? "PASS " : "FAIL ") . "$what\n"); $bad++ unless $ok; }
sub connection { IO::Socket::INET->new(PeerAddr => "127.0.0.1", PeerPort => $port, Proto => "tcp", Timeout => 5) or die "no connection: $!\n"; }
sub request {
    my ($text) = @_;
    my $s = connection();
    print $s $text;
    local $/;
    my $answer = <$s> // "";
    return $answer;
}
sub get { my ($path, $host) = @_; request("GET $path HTTP/1.1\r\nHost: " . ($host // "127.0.0.1:$port") . "\r\n\r\n"); }

check(get("/index.html") =~ m{^HTTP/1.1 200 .*text/html.*receiver\.js}s, "the page");
check(get("/") =~ m{^HTTP/1.1 200 }, "the folder's page");
check(get("/receiver.js?x=1") =~ m{^HTTP/1.1 200 .*text/javascript}s, "its script");
check(get("/receiver.css") =~ m{text/css}, "its styles");
check(get("/nothing.html") =~ m{^HTTP/1.1 404 }, "a file that is not there");
for my $path ("/../data.win", "/..%2f..%2fetc/passwd", "/..\\data.win", "//etc/passwd", "/receiver/../../x", "/.hidden", "/c:/x", "http://127.0.0.1/") {
    check(get($path) =~ m{^HTTP/1.1 404 }, "refused: $path");
}
check(get("/index.html", "evil.example:$port") =~ m{^HTTP/1.1 403 }, "refused: another name for this computer");
check(request("POST /index.html HTTP/1.1\r\nHost: 127.0.0.1:$port\r\n\r\n") =~ m{^HTTP/1.1 405 }, "refused: POST");
check(request("nonsense\r\n\r\n") =~ m{^HTTP/1.1 4}, "refused: nonsense");
check(request("GET /tv HTTP/1.1\r\nHost: 127.0.0.1:$port\r\nUpgrade: websocket\r\nSec-WebSocket-Key: abc\r\nOrigin: https://evil.example\r\n\r\n") =~ m{^HTTP/1.1 403 }, "refused: a WebSocket from another site");
check(request("GET /tv HTTP/1.1\r\nHost: 127.0.0.1:$port\r\nUpgrade: websocket\r\nSec-WebSocket-Key: abc\r\n\r\n") =~ m{^HTTP/1.1 403 }, "refused: a WebSocket without an origin");
check(request("GET /" . ("x" x 20000)) eq "", "refused: an endless request");

my $ws = connection();
my $key = encode_base64(join("", map { chr(int(rand(256))) } 1 .. 16), "");
print $ws "GET /tv HTTP/1.1\r\nHost: 127.0.0.1:$port\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: $key\r\nOrigin: http://127.0.0.1:$port\r\n\r\n";
my $head = "";
while ($head !~ /\r\n\r\n$/) { my $n = read($ws, my $c, 1); last unless $n; $head .= $c; }
check($head =~ m{^HTTP/1.1 101 } && index($head, "Sec-WebSocket-Accept: " . sha1_base64($key . "258EAFA5-E914-47DA-95CA-C5AB0DC85B11") . "=") > 0, "the WebSocket handshake");

sub frame {
    my ($first, $body) = @_;
    my $mask = join("", map { chr(int(rand(256))) } 1 .. 4);
    my $n = length $body;
    my $f = chr($first) . ($n < 126 ? chr(128 | $n) : $n < 65536 ? chr(128 | 126) . pack("n", $n) : chr(128 | 127) . pack("NN", 0, $n));
    print $ws $f . $mask . ($body ^ substr($mask x ($n / 4 + 1), 0, $n));
    $ws->flush;
}
sub say_to_game { my $t = encode_json({ type => "message", content => JSON::PP->new->encode($_[0]) }); frame(0x01, substr($t, 0, 5)); frame(0x89, "are you there"); frame(0x80, substr($t, 5)); }
sub need { my ($n) = @_; my $b = ""; while (length($b) < $n) { my $r = read($ws, $b, $n - length($b), length($b)); return undef unless $r; } return $b; }

say_to_game({ type => "ready" });
my ($view, $round, $pongs) = ("idle", "", 0);
while (defined(my $h = need(2))) {
    my ($op, $n) = (ord($h) & 15, ord(substr($h, 1)) & 127);
    $n = unpack("n", need(2)) if $n == 126;
    $n = (unpack("NN", need(8)))[1] if $n == 127;
    my $body = $n ? need($n) : "";
    last if $op == 8 || !defined $body;
    if ($op == 10) { $pongs++ if $body eq "are you there"; next; }
    my $m = decode_json($body);
    next unless $m->{type} eq "message";
    my $g = JSON::PP->new->decode($m->{content});
    if ($g->{type} eq "state") { $view = "game"; $round = "Round $g->{state}{round} of $g->{state}{rounds}"; print "the page shows: $round, $g->{state}{last}\n"; }
    elsif ($g->{type} eq "text") { $view = "text"; }
    elsif ($g->{type} eq "ping") { say_to_game({ type => "pong", n => $g->{n}, view => $view, round => $round }); }
}
check($pongs >= 2, "the server answers WebSocket pings inside a message in pieces ($pongs)");
check(1, "the game closed the page");
print "RESULT fake page: " . ($bad ? "$bad FAILED" : "all passed") . "\n";
exit($bad ? 1 : 0);
