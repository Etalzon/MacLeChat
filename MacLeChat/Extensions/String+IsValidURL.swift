// Extensions/String+IsValidURL.swift

import Foundation

extension String {
    func isValidURL() -> Bool {
        guard let url = URL(string: self),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty,
              url.user == nil,
              url.password == nil
        else {
            return false
        }

        return true
    }
}
