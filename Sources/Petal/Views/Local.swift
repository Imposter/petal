import SwiftUI

/// A view's own state, like `@State`.
///
/// In the macOS 26 and later SDKs `@State` is a compiler macro whose plugin ships only with Xcode, so a
/// view using it doesn't build with the Command Line Tools. This wraps a `@StateObject` instead, which
/// builds everywhere and keeps its value for the life of the view in the same way.
@propertyWrapper
struct Local<Value>: DynamicProperty {
    @StateObject private var box: Box

    init(wrappedValue: Value) {
        _box = StateObject(wrappedValue: Box(wrappedValue))
    }

    var wrappedValue: Value {
        get { box.value }
        nonmutating set { box.value = newValue }
    }

    var projectedValue: Binding<Value> {
        Binding(get: { box.value }, set: { box.value = $0 })
    }

    final class Box: ObservableObject {
        @Published var value: Value
        init(_ value: Value) { self.value = value }
    }
}
