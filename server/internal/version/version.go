package version

import "fmt"

// Version is the semantic version of velvetpass-server.
// Bump this value whenever server code changes before deploying.
var (
	Version   = "0.3.2.0004"
	GitCommit = "dev"
	BuildTime = "unknown"
)

// String returns a formatted version summary for logs and CLI flags.
func String() string {
	return fmt.Sprintf("v%s (commit=%s, built=%s)", Version, GitCommit, BuildTime)
}
