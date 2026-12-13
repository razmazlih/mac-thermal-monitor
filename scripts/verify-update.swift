import CryptoKit
import Foundation

// Verify with the key shipped to users, independently of the signing account.
let args = CommandLine.arguments
let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: URL(fileURLWithPath: args[1])), format: nil) as! [String: Any]
let key = try Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: plist["SUPublicEDKey"] as! String)!)
let xml = try XMLDocument(contentsOf: URL(fileURLWithPath: args[2]))
let enclosure = try xml.nodes(forXPath: "/rss/channel/item/enclosure").first as! XMLElement
let signature = Data(base64Encoded: enclosure.attribute(forName: "sparkle:edSignature")!.stringValue!)!
var bytes = try Data(contentsOf: URL(fileURLWithPath: args[3]))
guard key.isValidSignature(signature, for: bytes) else { fatalError("Invalid archive signature") }
bytes[0] ^= 1
precondition(!key.isValidSignature(signature, for: bytes), "Tampered update accepted")
print("Verified update signature and rejected modified archive")
