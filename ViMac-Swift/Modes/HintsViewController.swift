//
//  HintsViewController.swift
//  Vimac
//
//  Created by Dexter Leng on 24/2/21.
//  Copyright © 2021 Dexter Leng. All rights reserved.
//

import Cocoa

class HintsViewController: NSViewController {
    let hints: [Hint]
    let textSize: CGFloat
    var typed: String

    var hintViews: [HintView]!
    
    init(hints: [Hint], textSize: CGFloat, typed: String = "") {
        self.hints = hints
        self.textSize = textSize
        self.typed = typed
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError()
    }
    
    override func loadView() {
        self.view = NSView()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        
        self.hintViews = hints
            .map { renderHint($0) }
            .compactMap({ $0 })

        separateOverlappingHints(self.hintViews)

        for hintView in self.hintViews {
            self.view.addSubview(hintView)
        }
    }
    
    func updateTyped(typed: String) {
        guard let hintViews = self.hintViews else { return }
        
        self.typed = typed
        hintViews.forEach { hintView in
            hintView.isHidden = true
            if hintView.hintTextView!.stringValue.starts(with: typed.uppercased()) {
                hintView.updateTypedText(typed: typed)
                hintView.isHidden = false
            }
        }
    }
    
    func rotateHints() {
        for hintView in hintViews {
            hintView.removeFromSuperview()
        }
        
        let shuffledHintViews = hintViews.shuffled()
        for hintView in shuffledHintViews {
            self.view.addSubview(hintView)
        }
        self.hintViews = shuffledHintViews
    }

    // nudge hints rightwards so labels of nearby elements don't overlap.
    // clicks use the element's frame, so moving the label is safe.
    private func separateOverlappingHints(_ hintViews: [HintView]) {
        var placedFrames: [NSRect] = []
        let sorted = hintViews.sorted {
            ($0.frame.origin.y, $0.frame.origin.x) < ($1.frame.origin.y, $1.frame.origin.x)
        }
        for hintView in sorted {
            var frame = NSRect(origin: hintView.frame.origin, size: hintView.intrinsicContentSize)
            for _ in 0..<10 {
                guard let overlapping = placedFrames.first(where: { $0.intersects(frame) }) else { break }
                frame.origin.x = overlapping.maxX + 1
            }
            hintView.frame.origin = frame.origin
            placedFrames.append(frame)
        }
    }

    // are you changing the location where hints are rendered?
    // make sure to update HintModeController#performHintAction as well
    func renderHint(_ hint: Hint) -> HintView? {
        let view = HintView(associatedElement: hint.element, hintTextSize: CGFloat(textSize), hintText: hint.text, typedHintText: "")
        guard let elementFrame = self.elementFrame(hint.element) else { return nil }
        
        let hintOrigin: NSPoint = {
            // position hint on bottom-left of AXLinks (see #373)
            if hint.element.role == "AXLink" {
                return elementFrame.origin
            }
            
            // position hint on center of element
            let elementCenter = GeometryUtils.center(elementFrame)
            return NSPoint(
                x: elementCenter.x - (view.intrinsicContentSize.width / 2),
                y: elementCenter.y - (view.intrinsicContentSize.height / 2)
            )
        }()

        if hintOrigin.x.isNaN || hintOrigin.y.isNaN {
            return nil
        }

        view.frame.origin = hintOrigin
        return view
    }
    
    func elementFrame(_ element: Element) -> NSRect? {
        guard let window = self.view.window else { return nil }

        let globalFrame = GeometryUtils.convertAXFrameToGlobal(
            element.clippedFrame ?? element.frame)
        let windowFrame = window.convertFromScreen(globalFrame)
        let viewFrame = window.contentView?.convert(windowFrame, to: self.view)
        
        return viewFrame
    }
}
