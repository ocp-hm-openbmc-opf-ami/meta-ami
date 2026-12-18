#pragma once

#include <string>

namespace est::config
{

// Reads and writes the shell-style key="value" EST client config file.
// Only the requested key is touched; all other lines and comments are
// preserved so est-enroll.sh can keep sourcing the same file.
class ConfFile
{
  public:
    explicit ConfFile(std::string path);

    // Unquoted value for key, or empty string if the key is absent.
    std::string get(const std::string& key) const;

    // Set key to value, rewriting the file atomically (temp + rename).
    // Throws std::invalid_argument if value contains characters that are
    // unsafe inside a double-quoted shell assignment.
    void set(const std::string& key, const std::string& value);

  private:
    std::string path;
};

// Rejects characters that are special inside a double-quoted shell string
// (", `, $, \, newline). The config file is sourced by est-enroll.sh, so
// allowing these would be a command-injection vector.
void validate(const std::string& value);

// Per-property validators. Each throws std::invalid_argument on bad input.
// Server: non-empty hostname/FQDN, IPv4 literal, or IPv6 literal.
void validateServer(const std::string& value);
// Port: decimal number in the range 1..65535.
void validatePort(const std::string& value);
// User: HTTP basic-auth username; rejects ':', whitespace and control chars.
void validateUser(const std::string& value);
// Password: HTTP basic-auth password; rejects control chars.
void validatePassword(const std::string& value);
// CACert: absolute filesystem path without ".." traversal.
void validateCACert(const std::string& value);

} // namespace est::config
