import UIKit
import ReplayKit
import AVFoundation

final class MainViewController: UIViewController {

    private var s = Settings.shared
    private let table = UITableView(frame: .zero, style: .insetGrouped)

    private enum Row {
        case mode, aim, fov, smooth, prediction, head, gate, espBox, espLine, espDist, source, reload, start
    }
    private let rows: [[Row]] = [
        [.mode],
        [.aim, .fov, .smooth, .prediction, .head],
        [.gate],
        [.espBox, .espLine, .espDist],
        [.source, .reload],
        [.start]
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "FF External"
        view.backgroundColor = .systemGroupedBackground
        table.dataSource = self
        table.delegate = self
        table.frame = view.bounds
        table.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        table.register(SwitchCell.self, forCellReuseIdentifier: "switch")
        table.register(SliderCell.self, forCellReuseIdentifier: "slider")
        view.addSubview(table)
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Start", style: .done,
                                                            target: self, action: #selector(startBroadcast))
        Settings.shared.load()
    }

    @objc private func startBroadcast() {
        s.save()
        RPBroadcastActivityViewController.load { vc, err in
            guard let vc = vc else {
                self.alert("Broadcast unavailable: \(err?.localizedDescription ?? "unknown")")
                return
            }
            vc.delegate = self
            self.present(vc, animated: true)
        }
    }

    private func alert(_ m: String) {
        let a = UIAlertController(title: "Info", message: m, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default))
        present(a, animated: true)
    }
}

extension MainViewController: RPBroadcastActivityViewControllerDelegate {
    func broadcastActivityViewController(_ c: RPBroadcastActivityViewController,
                                         didFinishWith broadcastController: RPBroadcastController?,
                                         error: Error?) {
        c.dismiss(animated: true) {
            broadcastController?.startBroadcast { err in
                if let err = err { self.alert("\(err.localizedDescription)") }
            }
        }
    }
}

extension MainViewController: UITableViewDataSource, UITableViewDelegate {
    func numberOfSections(in tableView: UITableView) -> Int { rows.count }
    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { rows[s].count }

    func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
        let row = rows[i.section][i.row]
        switch row {
        case .mode:
            let c = UITableViewCell(style: .value1, reuseIdentifier: nil)
            c.textLabel?.text = "Engine"
            c.detailTextLabel?.text = s.mode == .vision ? "Vision (no offsets)" : "Memory (needs offsets)"
            c.accessoryType = .disclosureIndicator
            return c
        case .aim:
            let c = t.dequeueReusableCell(withIdentifier: "switch", for: i) as! SwitchCell
            c.configure("Aimbot", s.aimEnabled) { self.s.aimEnabled = $0 }
            return c
        case .fov:
            let c = t.dequeueReusableCell(withIdentifier: "slider", for: i) as! SliderCell
            c.configure("FOV", 0.02...0.35, Float(s.fov)) { self.s.fov = Double($0) }
            return c
        case .smooth:
            let c = t.dequeueReusableCell(withIdentifier: "slider", for: i) as! SliderCell
            c.configure("Smooth", 0.15...1.0, Float(s.smooth)) { self.s.smooth = Double($0) }
            return c
        case .prediction:
            let c = t.dequeueReusableCell(withIdentifier: "slider", for: i) as! SliderCell
            c.configure("Prediction", 0...1.5, Float(s.prediction)) { self.s.prediction = Double($0) }
            return c
        case .head:
            let c = t.dequeueReusableCell(withIdentifier: "slider", for: i) as! SliderCell
            c.configure("Head offset", 0...0.4, Float(s.headOffset)) { self.s.headOffset = Double($0) }
            return c
        case .gate:
            let c = t.dequeueReusableCell(withIdentifier: "switch", for: i) as! SwitchCell
            c.configure("Aim only while firing", s.fireGateEnabled) { self.s.fireGateEnabled = $0 }
            return c
        case .espBox:
            let c = t.dequeueReusableCell(withIdentifier: "switch", for: i) as! SwitchCell
            c.configure("ESP box", s.espBox) { self.s.espBox = $0 }
            return c
        case .espLine:
            let c = t.dequeueReusableCell(withIdentifier: "switch", for: i) as! SwitchCell
            c.configure("ESP line", s.espLine) { self.s.espLine = $0 }
            return c
        case .espDist:
            let c = t.dequeueReusableCell(withIdentifier: "switch", for: i) as! SwitchCell
            c.configure("ESP distance", s.espDistance) { self.s.espDistance = $0 }
            return c
        case .source:
            let c = UITableViewCell(style: .value1, reuseIdentifier: nil)
            c.textLabel?.text = "Signatures URL"
            c.detailTextLabel?.text = s.remoteSource.isEmpty ? "none" : "set"
            c.accessoryType = .disclosureIndicator
            return c
        case .reload:
            let c = UITableViewCell(style: .default, reuseIdentifier: nil)
            c.textLabel?.text = "Reload offsets now"
            c.textLabel?.textColor = .systemBlue
            return c
        case .start:
            let c = UITableViewCell(style: .default, reuseIdentifier: nil)
            c.textLabel?.text = "Start broadcast"
            c.textLabel?.textColor = .systemBlue
            return c
        }
    }

    func tableView(_ t: UITableView, didSelectRowAt i: IndexPath) {
        t.deselectRow(at: i, animated: true)
        switch rows[i.section][i.row] {
        case .mode:
            s.mode = s.mode == .vision ? .memory : .vision
            t.reloadRows(at: [i], with: .none)
        case .source:
            let a = UIAlertController(title: "Signatures URL", message: nil, preferredStyle: .alert)
            a.addTextField { $0.text = self.s.remoteSource; $0.placeholder = "https://raw.githubusercontent.com/..." }
            a.addAction(UIAlertAction(title: "Save", style: .default) { _ in
                self.s.remoteSource = a.textFields?.first?.text ?? ""
                self.s.save()
                t.reloadRows(at: [i], with: .none)
            })
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            present(a, animated: true)
        case .reload:
            s.save()
            alert("Will re-fetch and re-resolve on next broadcast start.")
        case .start:
            startBroadcast()
        default: break
        }
    }
}

final class SwitchCell: UITableViewCell {
    private let sw = UISwitch()
    private var onChange: ((Bool) -> Void)?
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        sw.addTarget(self, action: #selector(fired), for: .valueChanged)
        accessoryView = sw
    }
    required init?(coder: NSCoder) { fatalError() }
    func configure(_ t: String, _ v: Bool, _ c: @escaping (Bool) -> Void) {
        textLabel?.text = t; sw.isOn = v; onChange = c
    }
    @objc private func fired() { onChange?(sw.isOn) }
}

final class SliderCell: UITableViewCell {
    private let sl = UISlider()
    private var onChange: ((Float) -> Void)?
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        sl.translatesAutoresizingMaskIntoConstraints = false
        sl.addTarget(self, action: #selector(fired), for: .valueChanged)
        contentView.addSubview(sl)
        NSLayoutConstraint.activate([
            sl.leadingAnchor.constraint(equalTo: textLabel!.trailingAnchor, constant: 16),
            sl.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            sl.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            sl.widthAnchor.constraint(greaterThanOrEqualToConstant: 140)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
    func configure(_ t: String, _ r: ClosedRange<Float>, _ v: Float, _ c: @escaping (Float) -> Void) {
        textLabel?.text = t
        sl.minimumValue = r.lowerBound; sl.maximumValue = r.upperBound; sl.value = v
        onChange = c
    }
    @objc private func fired() { onChange?(sl.value) }
}