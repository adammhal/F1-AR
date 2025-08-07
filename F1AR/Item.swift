//
//  Item.swift
//  F1AR
//
//  Created by Adam Mhal on 8/7/25.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
