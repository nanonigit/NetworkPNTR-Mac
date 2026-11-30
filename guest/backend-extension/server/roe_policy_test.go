package server

import (
	"strings"
	"testing"
)

func validRoEProfileInput() roeProfileInput {
	return roeProfileInput{
		Name: "  Example assessment  ",
		Includes: []roeTargetRule{
			{Kind: "hostname_and_subdomains", Value: "Example.COM."},
			{Kind: "cidr", Value: "8.8.8.0/24"},
		},
		Excludes: []roeTargetRule{
			{Kind: "hostname", Value: "blocked.example.com"},
			{Kind: "ip", Value: "8.8.8.9"},
		},
		Ports:              []roePort{{Protocol: "tcp", Port: 443}, {Protocol: "tcp", Port: 80}},
		TestClasses:        []string{"http_observation", "tcp_connect"},
		MaxRequests:        1000,
		MaxConcurrency:     4,
		MaxDurationSeconds: 900,
	}
}

func TestNormalizeRoEProfileCanonicalizesAndHashesPolicy(t *testing.T) {
	input := validRoEProfileInput()
	input.Includes = append(input.Includes, roeTargetRule{Kind: "hostname", Value: "bücher.example."})
	profile, err := normalizeRoEProfile(input)
	if err != nil {
		t.Fatal(err)
	}
	if profile.Name != "Example assessment" {
		t.Fatalf("name = %q", profile.Name)
	}
	includeRules := make(map[string]bool, len(profile.Includes))
	for _, rule := range profile.Includes {
		includeRules[rule.Kind+"|"+rule.Value] = true
	}
	if len(includeRules) != 3 || !includeRules["hostname|xn--bcher-kva.example"] ||
		!includeRules["cidr|8.8.8.0/24"] || !includeRules["hostname_and_subdomains|example.com"] {
		t.Fatalf("includes were not canonical: %#v", profile.Includes)
	}
	if profile.Ports[0] != (roePort{Protocol: "tcp", Port: 80}) ||
		profile.Ports[1] != (roePort{Protocol: "tcp", Port: 443}) {
		t.Fatalf("ports were not canonical and sorted: %#v", profile.Ports)
	}
	if len(profile.Digest) != 64 || strings.Trim(profile.Digest, "0123456789abcdef") != "" {
		t.Fatalf("invalid SHA-256 digest: %q", profile.Digest)
	}

	reordered := validRoEProfileInput()
	reordered.Name = "Example assessment"
	reordered.Includes[0].Value = "example.com"
	reordered.Includes[1].Value = "8.8.8.0/24"
	reordered.Excludes[0].Value = "blocked.example.com"
	reordered.Excludes[1].Value = "8.8.8.9"
	reordered.Ports[0], reordered.Ports[1] = reordered.Ports[1], reordered.Ports[0]
	reordered.TestClasses[0], reordered.TestClasses[1] = reordered.TestClasses[1], reordered.TestClasses[0]
	reorderedProfile, err := normalizeRoEProfile(reordered)
	if err != nil {
		t.Fatal(err)
	}
	if profile.Digest == reorderedProfile.Digest {
		t.Fatal("distinct profiles unexpectedly shared a digest")
	}
	reordered.Includes = []roeTargetRule{
		{Kind: "hostname_and_subdomains", Value: "example.com"},
		{Kind: "cidr", Value: "8.8.8.0/24"},
		{Kind: "hostname", Value: "xn--bcher-kva.example"},
	}
	reordered.Excludes = []roeTargetRule{
		{Kind: "hostname", Value: "blocked.example.com"},
		{Kind: "ip", Value: "8.8.8.9"},
	}
	reorderedProfile, err = normalizeRoEProfile(reordered)
	if err != nil {
		t.Fatal(err)
	}
	if profile.Digest != reorderedProfile.Digest {
		t.Fatal("canonical-equivalent policy changed digest")
	}
}

func TestRoEPolicyAllowsOnlyIncludedEndpointAndTestClass(t *testing.T) {
	profile, err := normalizeRoEProfile(validRoEProfileInput())
	if err != nil {
		t.Fatal(err)
	}
	cases := []struct {
		name      string
		host      string
		ip        string
		protocol  string
		port      uint16
		testClass string
		allow     bool
	}{
		{"included apex", "example.com", "8.8.4.4", "tcp", 443, "http_observation", true},
		{"included subdomain", "api.example.com", "1.1.1.1", "tcp", 80, "tcp_connect", true},
		{"excluded exact host", "blocked.example.com", "8.8.4.4", "tcp", 443, "http_observation", false},
		{"excluded child of exact host", "x.blocked.example.com", "1.0.0.1", "tcp", 443, "http_observation", true},
		{"outside host", "example.net", "9.9.9.9", "tcp", 443, "http_observation", false},
		{"wrong port", "example.com", "8.8.4.4", "tcp", 22, "tcp_connect", false},
		{"wrong protocol", "example.com", "8.8.4.4", "udp", 443, "http_observation", false},
		{"wrong test class", "example.com", "8.8.4.4", "tcp", 443, "credential_test", false},
		{"private resolved address", "example.com", "10.0.0.4", "tcp", 443, "http_observation", false},
		{"excluded IP", "", "8.8.8.9", "tcp", 443, "tcp_connect", false},
		{"included CIDR", "", "8.8.8.8", "tcp", 443, "tcp_connect", true},
		{"missing resolved address", "example.com", "", "tcp", 443, "http_observation", false},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got := profile.allows(roeEndpoint{
				Host: tc.host, IP: tc.ip, Protocol: tc.protocol, Port: tc.port, TestClass: tc.testClass,
			})
			if got != tc.allow {
				t.Fatalf("allows(%+v) = %v, want %v", tc, got, tc.allow)
			}
		})
	}
}

func TestNormalizeRoEProfileRejectsUnsafeOrAmbiguousInputs(t *testing.T) {
	tests := []struct {
		name   string
		mutate func(*roeProfileInput)
	}{
		{"empty include list", func(p *roeProfileInput) { p.Includes = nil }},
		{"wildcard hostname", func(p *roeProfileInput) { p.Includes[0].Value = "*.example.com" }},
		{"unknown target kind", func(p *roeProfileInput) { p.Includes[0].Kind = "url" }},
		{"public suffix only", func(p *roeProfileInput) { p.Includes[0] = roeTargetRule{Kind: "hostname", Value: "com"} }},
		{"invalid hostname label", func(p *roeProfileInput) { p.Includes[0].Value = "bad..example.com" }},
		{"hostname rule with IP", func(p *roeProfileInput) { p.Includes[0] = roeTargetRule{Kind: "hostname", Value: "8.8.8.4"} }},
		{"invalid IP", func(p *roeProfileInput) { p.Includes[1] = roeTargetRule{Kind: "ip", Value: "8.8.8.999"} }},
		{"host bits in CIDR", func(p *roeProfileInput) { p.Includes[1].Value = "8.8.8.4/24" }},
		{"duplicate canonical target", func(p *roeProfileInput) {
			p.Includes = append(p.Includes, roeTargetRule{Kind: "hostname_and_subdomains", Value: "example.com"})
		}},
		{"invalid port", func(p *roeProfileInput) { p.Ports[0].Port = 0 }},
		{"unsupported protocol", func(p *roeProfileInput) { p.Ports[0].Protocol = "icmp" }},
		{"duplicate port", func(p *roeProfileInput) { p.Ports[1] = p.Ports[0] }},
		{"unknown test class", func(p *roeProfileInput) { p.TestClasses = append(p.TestClasses, "arbitrary_shell") }},
		{"no test classes", func(p *roeProfileInput) { p.TestClasses = nil }},
		{"unbounded request count", func(p *roeProfileInput) { p.MaxRequests = 0 }},
		{"excessive concurrency", func(p *roeProfileInput) { p.MaxConcurrency = 1 << 20 }},
		{"excessive duration", func(p *roeProfileInput) { p.MaxDurationSeconds = 1 << 30 }},
		{"blank name", func(p *roeProfileInput) { p.Name = "  " }},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			input := validRoEProfileInput()
			tc.mutate(&input)
			if _, err := normalizeRoEProfile(input); err == nil {
				t.Fatal("unsafe profile unexpectedly accepted")
			}
		})
	}
}

func TestRoEExecutionModesRequireExplicitUnrestrictedAcknowledgement(t *testing.T) {
	profile, err := normalizeRoEProfile(validRoEProfileInput())
	if err != nil {
		t.Fatal(err)
	}
	insideScope := roeEndpoint{
		Host: "example.com", IP: "8.8.4.4", Protocol: "tcp", Port: 443, TestClass: "http_observation",
	}
	outsideScope := roeEndpoint{
		Host: "outside.example.net", IP: "9.9.9.9", Protocol: "tcp", Port: 443, TestClass: "http_observation",
	}
	unrestrictedEndpoint := roeEndpoint{
		Host: "192.168.1.45", IP: "192.168.1.45", Protocol: "udp", Port: 65535, TestClass: "unbounded_probe",
	}
	mismatchedEndpoint := roeEndpoint{
		Host: "192.168.1.45", IP: "192.168.1.46", Protocol: "udp", Port: 65535,
	}
	cases := []struct {
		name     string
		policy   roeExecutionPolicy
		endpoint roeEndpoint
		want     bool
	}{
		{"local-only denies network", roeExecutionPolicy{Mode: roeNetworkModeOffline}, insideScope, false},
		{"scoped mode allows a matching endpoint", roeExecutionPolicy{Mode: roeNetworkModeRoE, Profile: &profile}, insideScope, true},
		{"scoped mode denies an outside endpoint", roeExecutionPolicy{Mode: roeNetworkModeRoE, Profile: &profile}, outsideScope, false},
		{"scoped mode fails without a profile", roeExecutionPolicy{Mode: roeNetworkModeRoE}, insideScope, false},
		{"unrestricted mode requires acknowledgement", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted}, unrestrictedEndpoint, false},
		{"unrestricted mode requires an authorization disposition", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true}, unrestrictedEndpoint, false},
		{"unverified authorization can continue explicitly", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: roeAuthorizationUnverifiedContinue}, unrestrictedEndpoint, true},
		{"user-attested authorization can continue", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: roeAuthorizationSelfAttested}, unrestrictedEndpoint, true},
		{"unknown authorization disposition denies network", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: "unknown"}, unrestrictedEndpoint, false},
		{"unknown mode denies network", roeExecutionPolicy{Mode: "unknown", UnrestrictedAcknowledged: true}, unrestrictedEndpoint, false},
		{"unrestricted mode still requires a resolved destination", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true}, roeEndpoint{Protocol: "udp", Port: 53}, false},
		{"unrestricted mode rejects host and address mismatch", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: roeAuthorizationUnverifiedContinue}, mismatchedEndpoint, false},
		{"unrestricted mode rejects malformed host", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: roeAuthorizationUnverifiedContinue}, roeEndpoint{Host: "https://example.com/path", IP: "9.9.9.9", Protocol: "tcp", Port: 443}, false},
		{"unrestricted mode rejects protocol injection characters", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: roeAuthorizationUnverifiedContinue}, roeEndpoint{IP: "9.9.9.9", Protocol: "tcp;echo", Port: 443}, false},
		{"unrestricted mode accepts any well-formed hostname", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: roeAuthorizationUnverifiedContinue}, roeEndpoint{Host: "outside.example.net", IP: "9.9.9.9", Protocol: "tcp", Port: 22}, true},
		{"unrestricted mode accepts an address without a hostname or port", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: roeAuthorizationUnverifiedContinue}, roeEndpoint{IP: "127.0.0.1", Protocol: "icmp"}, true},
		{"unrestricted mode rejects an invalid resolved address", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: roeAuthorizationUnverifiedContinue}, roeEndpoint{Host: "example.com", IP: "not-an-ip", Protocol: "tcp", Port: 443}, false},
		{"unrestricted mode rejects unspecified destinations", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: roeAuthorizationUnverifiedContinue}, roeEndpoint{IP: "0.0.0.0", Protocol: "tcp", Port: 443}, false},
		{"unrestricted mode rejects zoned addresses", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: roeAuthorizationUnverifiedContinue}, roeEndpoint{IP: "fe80::1%en0", Protocol: "tcp", Port: 443}, false},
		{"unrestricted mode rejects local sockets", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: roeAuthorizationUnverifiedContinue}, roeEndpoint{IP: "9.9.9.9", Protocol: "unixgram", Port: 443}, false},
		{"unrestricted mode rejects oversized protocol names", roeExecutionPolicy{Mode: roeNetworkModeUnrestricted, UnrestrictedAcknowledged: true, AuthorizationDisposition: roeAuthorizationUnverifiedContinue}, roeEndpoint{IP: "9.9.9.9", Protocol: strings.Repeat("a", 33), Port: 443}, false},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if got := tc.policy.allows(tc.endpoint); got != tc.want {
				t.Fatalf("allows(%+v) = %v, want %v", tc.policy, got, tc.want)
			}
		})
	}
}
