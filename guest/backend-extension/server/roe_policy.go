package server

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/netip"
	"sort"
	"strings"
	"unicode"
	"unicode/utf8"

	"golang.org/x/net/idna"
	"golang.org/x/net/publicsuffix"
)

const (
	roeMaxTargets      = 256
	roeMaxPorts        = 256
	roeMaxTestClasses  = 16
	roeMaxRequests     = 100_000
	roeMaxConcurrency  = 32
	roeMaxDurationSecs = 8 * 60 * 60
)

var errInvalidRoEProfile = errors.New("invalid RoE profile")

type roeTargetRule struct {
	Kind  string `json:"kind"`
	Value string `json:"value"`
}

type roePort struct {
	Protocol string `json:"protocol"`
	Port     uint16 `json:"port"`
}

type roeProfileInput struct {
	Name               string          `json:"name"`
	Includes           []roeTargetRule `json:"includes"`
	Excludes           []roeTargetRule `json:"excludes"`
	Ports              []roePort       `json:"ports"`
	TestClasses        []string        `json:"test_classes"`
	MaxRequests        int             `json:"max_requests"`
	MaxConcurrency     int             `json:"max_concurrency"`
	MaxDurationSeconds int             `json:"max_duration_seconds"`
}

type roeProfile struct {
	Name               string          `json:"name"`
	Includes           []roeTargetRule `json:"includes"`
	Excludes           []roeTargetRule `json:"excludes"`
	Ports              []roePort       `json:"ports"`
	TestClasses        []string        `json:"test_classes"`
	MaxRequests        int             `json:"max_requests"`
	MaxConcurrency     int             `json:"max_concurrency"`
	MaxDurationSeconds int             `json:"max_duration_seconds"`
	Digest             string          `json:"digest"`
}

type roeEndpoint struct {
	Host      string
	IP        string
	Protocol  string
	Port      uint16
	TestClass string
}

const (
	roeNetworkModeOffline              = "local_only"
	roeNetworkModeRoE                  = "roe"
	roeNetworkModeUnrestricted         = "unrestricted"
	roeAuthorizationSelfAttested       = "self_attested"
	roeAuthorizationUnverifiedContinue = "unverified_continue"
)

// roeExecutionPolicy is built from a server-validated, task-owned snapshot; do not decode it directly from client input.
type roeExecutionPolicy struct {
	Mode                     string
	Profile                  *roeProfile
	UnrestrictedAcknowledged bool
	AuthorizationDisposition string
}

var roeSupportedTestClasses = map[string]struct{}{
	"http_observation": {},
	"tcp_connect":      {},
	"port_scan":        {},
}

var roeDeniedPrefixes = []netip.Prefix{
	netip.MustParsePrefix("0.0.0.0/8"),
	netip.MustParsePrefix("10.0.0.0/8"),
	netip.MustParsePrefix("100.64.0.0/10"),
	netip.MustParsePrefix("127.0.0.0/8"),
	netip.MustParsePrefix("169.254.0.0/16"),
	netip.MustParsePrefix("172.16.0.0/12"),
	netip.MustParsePrefix("192.0.0.0/24"),
	netip.MustParsePrefix("192.0.2.0/24"),
	netip.MustParsePrefix("192.88.99.0/24"),
	netip.MustParsePrefix("192.168.0.0/16"),
	netip.MustParsePrefix("198.18.0.0/15"),
	netip.MustParsePrefix("198.51.100.0/24"),
	netip.MustParsePrefix("203.0.113.0/24"),
	netip.MustParsePrefix("224.0.0.0/4"),
	netip.MustParsePrefix("240.0.0.0/4"),
	netip.MustParsePrefix("::/128"),
	netip.MustParsePrefix("::1/128"),
	netip.MustParsePrefix("64:ff9b:1::/48"),
	netip.MustParsePrefix("100::/64"),
	netip.MustParsePrefix("2001::/23"),
	netip.MustParsePrefix("2001:db8::/32"),
	netip.MustParsePrefix("2002::/16"),
	netip.MustParsePrefix("fc00::/7"),
	netip.MustParsePrefix("fe80::/10"),
	netip.MustParsePrefix("ff00::/8"),
}

func normalizeRoEProfile(input roeProfileInput) (roeProfile, error) {
	name := strings.TrimSpace(input.Name)
	if name == "" || !utf8.ValidString(name) || utf8.RuneCountInString(name) > 120 {
		return roeProfile{}, errInvalidRoEProfile
	}
	for _, r := range name {
		if unicode.IsControl(r) {
			return roeProfile{}, errInvalidRoEProfile
		}
	}
	if len(input.Includes) == 0 || len(input.Includes) > roeMaxTargets ||
		len(input.Excludes) > roeMaxTargets || len(input.Ports) == 0 ||
		len(input.Ports) > roeMaxPorts || len(input.TestClasses) == 0 ||
		len(input.TestClasses) > roeMaxTestClasses ||
		input.MaxRequests < 1 || input.MaxRequests > roeMaxRequests ||
		input.MaxConcurrency < 1 || input.MaxConcurrency > roeMaxConcurrency ||
		input.MaxDurationSeconds < 1 || input.MaxDurationSeconds > roeMaxDurationSecs {
		return roeProfile{}, errInvalidRoEProfile
	}

	includes, err := normalizeRoETargetRules(input.Includes)
	if err != nil {
		return roeProfile{}, err
	}
	excludes, err := normalizeRoETargetRules(input.Excludes)
	if err != nil {
		return roeProfile{}, err
	}
	ports, err := normalizeRoEPorts(input.Ports)
	if err != nil {
		return roeProfile{}, err
	}
	classes, err := normalizeRoETestClasses(input.TestClasses)
	if err != nil {
		return roeProfile{}, err
	}

	profile := roeProfile{
		Name:               name,
		Includes:           includes,
		Excludes:           excludes,
		Ports:              ports,
		TestClasses:        classes,
		MaxRequests:        input.MaxRequests,
		MaxConcurrency:     input.MaxConcurrency,
		MaxDurationSeconds: input.MaxDurationSeconds,
	}
	canonical, err := json.Marshal(struct {
		Name               string          `json:"name"`
		Includes           []roeTargetRule `json:"includes"`
		Excludes           []roeTargetRule `json:"excludes"`
		Ports              []roePort       `json:"ports"`
		TestClasses        []string        `json:"test_classes"`
		MaxRequests        int             `json:"max_requests"`
		MaxConcurrency     int             `json:"max_concurrency"`
		MaxDurationSeconds int             `json:"max_duration_seconds"`
	}{
		Name: profile.Name, Includes: profile.Includes, Excludes: profile.Excludes,
		Ports: profile.Ports, TestClasses: profile.TestClasses,
		MaxRequests: profile.MaxRequests, MaxConcurrency: profile.MaxConcurrency,
		MaxDurationSeconds: profile.MaxDurationSeconds,
	})
	if err != nil {
		return roeProfile{}, errInvalidRoEProfile
	}
	sum := sha256.Sum256(canonical)
	profile.Digest = hex.EncodeToString(sum[:])
	return profile, nil
}

func normalizeRoETargetRules(rules []roeTargetRule) ([]roeTargetRule, error) {
	out := make([]roeTargetRule, 0, len(rules))
	seen := make(map[string]struct{}, len(rules))
	for _, rule := range rules {
		value := strings.TrimSpace(rule.Value)
		switch rule.Kind {
		case "hostname", "hostname_and_subdomains":
			host, err := normalizeRoEHostname(value)
			if err != nil {
				return nil, err
			}
			value = host
		case "ip":
			ip, err := netip.ParseAddr(value)
			if err != nil || ip.Zone() != "" {
				return nil, errInvalidRoEProfile
			}
			value = ip.Unmap().String()
		case "cidr":
			prefix, err := netip.ParsePrefix(value)
			if err != nil || prefix != prefix.Masked() {
				return nil, errInvalidRoEProfile
			}
			value = prefix.String()
		default:
			return nil, errInvalidRoEProfile
		}
		key := rule.Kind + "\x00" + value
		if _, ok := seen[key]; ok {
			return nil, errInvalidRoEProfile
		}
		seen[key] = struct{}{}
		out = append(out, roeTargetRule{Kind: rule.Kind, Value: value})
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].Kind == out[j].Kind {
			return out[i].Value < out[j].Value
		}
		return out[i].Kind < out[j].Kind
	})
	return out, nil
}

func normalizeRoEHostname(value string) (string, error) {
	value = strings.TrimSuffix(strings.TrimSpace(value), ".")
	if value == "" || strings.ContainsAny(value, "*/:@?#[]") {
		return "", errInvalidRoEProfile
	}
	ascii, err := idna.Lookup.ToASCII(value)
	if err != nil {
		return "", errInvalidRoEProfile
	}
	ascii = strings.ToLower(ascii)
	if len(ascii) > 253 || strings.Contains(ascii, "..") {
		return "", errInvalidRoEProfile
	}
	labels := strings.Split(ascii, ".")
	if len(labels) < 2 {
		return "", errInvalidRoEProfile
	}
	for _, label := range labels {
		if label == "" || len(label) > 63 || label[0] == '-' || label[len(label)-1] == '-' {
			return "", errInvalidRoEProfile
		}
	}
	if _, err := netip.ParseAddr(ascii); err == nil {
		return "", errInvalidRoEProfile
	}
	suffix, icann := publicsuffix.PublicSuffix(ascii)
	if icann && strings.EqualFold(suffix, ascii) {
		return "", errInvalidRoEProfile
	}
	return ascii, nil
}

func normalizeRoEPorts(ports []roePort) ([]roePort, error) {
	out := make([]roePort, 0, len(ports))
	seen := make(map[roePort]struct{}, len(ports))
	for _, port := range ports {
		if port.Protocol != "tcp" || port.Port == 0 {
			return nil, errInvalidRoEProfile
		}
		if _, ok := seen[port]; ok {
			return nil, errInvalidRoEProfile
		}
		seen[port] = struct{}{}
		out = append(out, port)
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].Protocol == out[j].Protocol {
			return out[i].Port < out[j].Port
		}
		return out[i].Protocol < out[j].Protocol
	})
	return out, nil
}

func normalizeRoETestClasses(classes []string) ([]string, error) {
	out := make([]string, 0, len(classes))
	seen := make(map[string]struct{}, len(classes))
	for _, class := range classes {
		if _, ok := roeSupportedTestClasses[class]; !ok {
			return nil, errInvalidRoEProfile
		}
		if _, ok := seen[class]; ok {
			return nil, errInvalidRoEProfile
		}
		seen[class] = struct{}{}
		out = append(out, class)
	}
	sort.Strings(out)
	return out, nil
}

func (profile roeProfile) allows(endpoint roeEndpoint) bool {
	if endpoint.Port == 0 || endpoint.Protocol != "tcp" {
		return false
	}
	if _, ok := roeSupportedTestClasses[endpoint.TestClass]; !ok {
		return false
	}
	if !containsString(profile.TestClasses, endpoint.TestClass) ||
		!containsRoEPort(profile.Ports, roePort{Protocol: endpoint.Protocol, Port: endpoint.Port}) {
		return false
	}

	host := ""
	ip := netip.Addr{}
	if endpoint.IP != "" {
		parsed, err := netip.ParseAddr(endpoint.IP)
		if err != nil || parsed.Zone() != "" {
			return false
		}
		ip = parsed.Unmap()
	}
	if endpoint.Host != "" {
		if hostIP, err := netip.ParseAddr(endpoint.Host); err == nil {
			if hostIP.Zone() != "" {
				return false
			}
			if !ip.IsValid() {
				ip = hostIP.Unmap()
			}
		} else {
			normalized, err := normalizeRoEHostname(endpoint.Host)
			if err != nil {
				return false
			}
			host = normalized
		}
	}
	if !ip.IsValid() || isDeniedRoEAddress(ip) {
		return false
	}
	if !matchesRoETarget(profile.Includes, host, ip) ||
		matchesRoETarget(profile.Excludes, host, ip) {
		return false
	}
	return true
}

// allows applies the selected task mode. Unrestricted deliberately bypasses RoE policy after explicit acknowledgement.
func (policy roeExecutionPolicy) allows(endpoint roeEndpoint) bool {
	switch policy.Mode {
	case roeNetworkModeOffline:
		return false
	case roeNetworkModeRoE:
		return policy.Profile != nil && policy.Profile.Digest != "" && policy.Profile.allows(endpoint)
	case roeNetworkModeUnrestricted:
		if !policy.UnrestrictedAcknowledged ||
			(policy.AuthorizationDisposition != roeAuthorizationSelfAttested &&
				policy.AuthorizationDisposition != roeAuthorizationUnverifiedContinue) {
			return false
		}
		return hasValidUnrestrictedEndpoint(endpoint)
	default:
		return false
	}
}

// hasValidUnrestrictedEndpoint validates only endpoint syntax; it intentionally applies no RoE scope or traffic limit.
func hasValidUnrestrictedEndpoint(endpoint roeEndpoint) bool {
	if !validUnrestrictedProtocol(endpoint.Protocol) || endpoint.IP == "" {
		return false
	}
	ip, err := netip.ParseAddr(endpoint.IP)
	if err != nil || ip.Zone() != "" || ip.IsUnspecified() {
		return false
	}
	if endpoint.Host == "" {
		return true
	}
	if hostIP, err := netip.ParseAddr(endpoint.Host); err == nil {
		return hostIP.Zone() == "" && hostIP.Unmap() == ip.Unmap()
	}
	_, err = normalizeRoEHostname(endpoint.Host)
	return err == nil
}

func validUnrestrictedProtocol(protocol string) bool {
	if len(protocol) == 0 || len(protocol) > 32 {
		return false
	}
	for _, r := range protocol {
		if !((r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') ||
			(r >= '0' && r <= '9') || r == ':' || r == '-') {
			return false
		}
	}
	return !strings.HasPrefix(strings.ToLower(protocol), "unix")
}

func matchesRoETarget(rules []roeTargetRule, host string, ip netip.Addr) bool {
	for _, rule := range rules {
		switch rule.Kind {
		case "hostname":
			if host != "" && host == rule.Value {
				return true
			}
		case "hostname_and_subdomains":
			if host != "" && (host == rule.Value || strings.HasSuffix(host, "."+rule.Value)) {
				return true
			}
		case "ip":
			target, err := netip.ParseAddr(rule.Value)
			if err == nil && ip.IsValid() && target.Unmap() == ip {
				return true
			}
		case "cidr":
			prefix, err := netip.ParsePrefix(rule.Value)
			if err == nil && ip.IsValid() && prefix.Contains(ip) {
				return true
			}
		}
	}
	return false
}

func isDeniedRoEAddress(ip netip.Addr) bool {
	if !ip.IsValid() || !ip.IsGlobalUnicast() || ip.IsPrivate() ||
		ip.IsLoopback() || ip.IsLinkLocalUnicast() || ip.IsLinkLocalMulticast() ||
		ip.IsMulticast() || ip.IsUnspecified() {
		return true
	}
	ip = ip.Unmap()
	for _, prefix := range roeDeniedPrefixes {
		if prefix.Contains(ip) {
			return true
		}
	}
	return false
}

func containsRoEPort(ports []roePort, value roePort) bool {
	for _, port := range ports {
		if port == value {
			return true
		}
	}
	return false
}

func containsString(values []string, value string) bool {
	for _, candidate := range values {
		if candidate == value {
			return true
		}
	}
	return false
}
