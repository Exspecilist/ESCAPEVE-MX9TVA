//
//  Item.swift
//  VinxaApp
//
//  Created by Ansh Mishra on 22/11/26.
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
