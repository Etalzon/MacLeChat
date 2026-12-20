/// Utils/NetworkErrorMessage.swift

import Foundation

enum NetworkErrorMessage {
    static func describe(_ error: Error, service: String) -> String {
        guard let urlError = error as? URLError else {
            return "\(service) : \(error.localizedDescription)"
        }

        switch urlError.code {
        case .notConnectedToInternet:
            return "Aucune connexion Internet. Vérifiez votre connexion puis réessayez."
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .networkConnectionLost:
            return "\(service) est inaccessible. Vérifiez l’adresse du serveur et qu’il est démarré."
        case .timedOut:
            return "La connexion à \(service) a expiré. Vérifiez le serveur puis réessayez."
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate:
            return "La connexion sécurisée à \(service) a échoué. Vérifiez le certificat du serveur."
        case .badServerResponse, .cannotParseResponse, .dataNotAllowed:
            return "\(service) a renvoyé une réponse invalide. Réessayez plus tard."
        default:
            return "\(service) : \(urlError.localizedDescription)"
        }
    }
}
