import SwiftUI
import UIKit

private let browseBackground = Color(white: 0.96)
private let tabBackground = Color(red: 0.12, green: 0.16, blue: 0.18)
private let catalogAccent = Color(red: 0.05, green: 0.40, blue: 0.41)

struct CatalogTabs: View {
    let catalog: Catalog

    var body: some View {
        TabView {
            NavigationStack {
                HomeView(catalog: catalog)
            }
            .tint(catalogAccent)
            .tabItem { Text("影视") }
            .toolbarBackground(tabBackground, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
            .toolbarColorScheme(.dark, for: .tabBar)

            NavigationStack {
                ProfileView(films: catalog.search(""))
            }
            .tint(catalogAccent)
            .tabItem { Text("我的") }
            .toolbarBackground(tabBackground, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
            .toolbarColorScheme(.dark, for: .tabBar)
        }
        .tint(.mint)
    }
}

private struct HomeView: View {
    let catalog: Catalog
    @EnvironmentObject private var history: HistoryStore
    @State private var selectedShelf: Int?
    @State private var dismissedWatch: WatchRecord?

    var body: some View {
        let allFilms = catalog.search("")
        let recent = history.records.lazy.compactMap { record -> (film: Film, record: WatchRecord)? in
            guard record.seconds.isFinite, record.seconds > 0,
                  let film = allFilms.first(where: { $0.id == record.id }),
                  record.selection(in: film) != nil else { return nil }
            return (film, record)
        }.first

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                NavigationLink {
                    SearchView(catalog: catalog)
                } label: {
                    Label("搜索", systemImage: "magnifyingglass")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 35)
                        .background(.white, in: RoundedRectangle(cornerRadius: 10))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("catalog-open-search")
                NavigationLink {
                    ShelfView(catalog: catalog, selection: selectedShelf)
                } label: {
                    QuickLink(title: "分类", icon: "square.grid.2x2")
                }
                .accessibilityIdentifier("catalog-open-categories")
                NavigationLink {
                    LibraryView(films: allFilms)
                } label: {
                    QuickLink(title: "收藏/历史", icon: "books.vertical")
                }
                .accessibilityIdentifier("catalog-open-library")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 15)
            .padding(.top, 12)
            ShelfTabs(shelves: catalog.data, selection: $selectedShelf)
                .padding(.top, 8)
                .padding(.bottom, 10)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 17) {
                    if selectedShelf == nil {
                        if !allFilms.isEmpty {
                            FeaturedFilms(films: Array(allFilms.prefix(3)), isDemo: catalog.isDemo)
                        }
                        if !allFilms.isEmpty {
                            Ranking(films: allFilms, isDemo: catalog.isDemo)
                        }
                    }
                    ForEach(Array(catalog.data.enumerated()), id: \.offset) { index, shelf in
                        if selectedShelf == nil || selectedShelf == index {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(shelf.name)
                                    .font(.headline)
                                    .accessibilityAddTraits(.isHeader)
                                FilmGrid(films: Array(shelf.vlist.prefix(6)))
                            }
                            .padding(.horizontal, 15)
                        }
                    }
                    if allFilms.isEmpty {
                        EmptyState(icon: "film", title: "片库暂无影片", message: "可在「我的」更换片库来源。")
                            .padding(.top, 40)
                    } else {
                        NavigationLink {
                            ShelfView(catalog: catalog, selection: selectedShelf)
                        } label: {
                            Label("查看更多", systemImage: "chevron.down")
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(.white, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(catalogAccent)
                        .accessibilityIdentifier("catalog-view-more")
                        .padding(.horizontal, 15)
                    }
                }
                .padding(.bottom, 16)
            }
        }
        .safeAreaInset(edge: .bottom, alignment: .leading, spacing: 0) {
            if let recent, recent.record != dismissedWatch {
                ResumeStrip(film: recent.film, record: recent.record) {
                    dismissedWatch = recent.record
                }
                .padding(.horizontal, 15)
                .padding(.bottom, 10)
            }
        }
        .background(browseBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.visible, for: .tabBar)
    }
}

private struct ShelfTabs: View {
    let shelves: [Shelf]
    @Binding var selection: Int?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                tab("全部", index: nil)
                ForEach(Array(shelves.enumerated()), id: \.offset) { index, shelf in
                    tab(shelf.name, index: index)
                }
            }
            .padding(.horizontal, 10)
        }
    }

    private func tab(_ title: String, index: Int?) -> some View {
        Button {
            selection = index
        } label: {
            Text(title)
                .font(.subheadline.weight(selection == index ? .semibold : .regular))
                .foregroundStyle(selection == index ? catalogAccent : .secondary)
                .padding(.horizontal, 10)
                .frame(minHeight: 35)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection == index ? .isSelected : [])
    }
}

private struct QuickLink: View {
    let title: String
    let icon: String

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 21, weight: .medium))
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }
}

private struct CatalogBackButton: View {
    let identifier: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "chevron.backward")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("返回")
        .accessibilityIdentifier(identifier)
    }
}

private struct FeaturedFilms: View {
    let films: [Film]
    let isDemo: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var page = 0

    var body: some View {
        TabView(selection: $page) {
            ForEach(Array(films.enumerated()), id: \.element.id) { index, film in
                NavigationLink {
                    FilmDetail(film: film)
                } label: {
                    GeometryReader { geometry in
                        let aspect = max(geometry.size.width, 1) / max(geometry.size.height, 1)
                        PosterView(film: film, aspect: aspect, radius: 0)
                            .overlay(alignment: .bottomLeading) {
                                VStack(alignment: .leading, spacing: 3) {
                                    if isDemo { Text("离线演示").font(.caption2) }
                                    Text(film.title).font(.subheadline.weight(.semibold))
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.top, 16)
                                .padding(.bottom, 23)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background {
                                    LinearGradient(colors: [.clear, .black.opacity(0.88)],
                                                   startPoint: .top, endPoint: .bottom)
                                }
                            }
                    }
                }
                .buttonStyle(.plain)
                .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: films.count > 1 ? .always : .never))
        .frame(height: 180)
        .clipped()
        .task(id: films.map(\.id)) {
            if !films.indices.contains(page) { page = 0 }
            guard films.count > 1 else { return }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: 6_000_000_000)
                } catch {
                    return
                }
                if !reduceMotion && !voiceOver {
                    withAnimation { page = (page + 1) % films.count }
                }
            }
        }
    }
}

private struct ResumeStrip: View {
    let film: Film
    let record: WatchRecord
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            NavigationLink {
                FilmDetail(film: film, resumeOnAppear: true)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.circle.fill")
                        .font(.title3)
                        .foregroundStyle(catalogAccent)
                    Text(Duration.seconds(min(record.seconds, 1_000_000)).formatted(.time(pattern: .minuteSecond)))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text(film.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("继续观看")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(catalogAccent)
                        .fixedSize()
                }
                .padding(.leading, 11)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("catalog-resume-watch")
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭继续观看提示")
            .accessibilityIdentifier("catalog-dismiss-resume")
        }
        .background(.white, in: Capsule())
        .overlay { Capsule().strokeBorder(.black.opacity(0.07)).allowsHitTesting(false) }
        .shadow(color: .black.opacity(0.09), radius: 7, y: 2)
    }
}

private struct Ranking: View {
    let films: [Film]
    let isDemo: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(isDemo ? "TOP榜单" : "片库推荐")
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                if isDemo {
                    Text("演示排序").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 15)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 8) {
                    ForEach(Array(films.prefix(10).enumerated()), id: \.element.id) { index, film in
                        NavigationLink {
                            FilmDetail(film: film)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                PosterView(film: film, aspect: 110.0 / 150, radius: 7)
                                    .frame(width: 110, height: 150)
                                    .overlay(alignment: .bottomTrailing) {
                                        if let remarks = film.remarks, !remarks.isEmpty {
                                            Text(remarks)
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                                .padding(.horizontal, 5)
                                                .padding(.top, 12)
                                                .padding(.bottom, 5)
                                                .frame(maxWidth: .infinity, alignment: .trailing)
                                                .background {
                                                    LinearGradient(colors: [.clear, .black.opacity(0.88)],
                                                                   startPoint: .top, endPoint: .bottom)
                                                }
                                        }
                                    }
                                    .overlay(alignment: .topLeading) {
                                        if isDemo {
                                            Text("\(index + 1)")
                                                .font(.caption.weight(.semibold).monospacedDigit())
                                                .foregroundStyle(.white)
                                                .frame(minWidth: 23, minHeight: 23)
                                                .background(catalogAccent,
                                                            in: RoundedRectangle(cornerRadius: 5))
                                                .padding(4)
                                        }
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 7))
                                Text(film.title)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(width: 110)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 15)
            }
        }
    }
}

private struct ShelfView: View {
    private enum Facet: String, CaseIterable {
        case genre = "类型"
        case area = "地区"
        case language = "语言"
        case year = "年份"

        var key: String {
            switch self {
            case .genre: return "genre"
            case .area: return "area"
            case .language: return "language"
            case .year: return "year"
            }
        }

        func values(in film: Film) -> [String] {
            let value: String?
            switch self {
            case .genre: value = film.genre
            case .area: value = film.area
            case .language: value = film.language
            case .year: value = film.year
            }
            let separators = CharacterSet(charactersIn: ",，、/／|｜;；")
            return (value ?? "").components(separatedBy: separators)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }

        func options(in films: [Film]) -> [String] {
            Set(films.flatMap(values(in:))).sorted { first, second in
                if self == .year { return first.localizedStandardCompare(second) == .orderedDescending }
                return first.localizedStandardCompare(second) == .orderedAscending
            }
        }
    }

    private enum Format: String, CaseIterable {
        case all = "全部集数"
        case single = "单集"
        case series = "多集"

        func includes(_ film: Film) -> Bool {
            guard self != .all else { return true }
            let count = film.lines?.map { $0.episodes.count }.max() ?? 0
            return self == .single ? count == 1 : count > 1
        }
    }

    private enum Sort: String, CaseIterable {
        case source = "片库顺序"
        case title = "按片名"
        case newest = "年份从新到旧"
        case oldest = "年份从旧到新"

        var usesYear: Bool { self == .newest || self == .oldest }

        func apply(to films: [Film]) -> [Film] {
            switch self {
            case .source:
                return films
            case .title:
                return films.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            case .newest, .oldest:
                let withYears = films.map { film in (film, Facet.year.values(in: film).compactMap(Int.init).max()) }
                return withYears.sorted { left, right in
                    guard let a = left.1 else { return false }
                    guard let b = right.1 else { return true }
                    return self == .newest ? a > b : a < b
                }.map(\.0)
            }
        }
    }

    let catalog: Catalog
    @State var selection: Int?
    @State private var filters: [Facet: String] = [:]
    @State private var format = Format.all
    @State private var sort = Sort.source

    var body: some View {
        let available = selection.flatMap { index in
            catalog.data.indices.contains(index) ? catalog.data[index].vlist : nil
        } ?? catalog.search("")
        let options = Dictionary(uniqueKeysWithValues: Facet.allCases.map { ($0, $0.options(in: available)) })
        let activeFilters = filters.filter { options[$0.key]?.contains($0.value) == true }
        let canSortByYear = options[.year]?.contains { Int($0) != nil } ?? false
        let activeSort = sort.usesYear && !canSortByYear ? Sort.source : sort
        let films = activeSort.apply(to: available.filter { film in
            format.includes(film) && activeFilters.allSatisfy { facet, value in
                facet.values(in: film).contains(value)
            }
        })

        VStack(spacing: 0) {
            HStack(spacing: 0) {
                CatalogBackButton(identifier: "catalog-categories-back")
                ShelfTabs(shelves: catalog.data, selection: $selection)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Facet.allCases, id: \.self) { facet in
                        if let values = options[facet], !values.isEmpty {
                            filterRow(facet, values: values, selected: activeFilters[facet])
                        }
                    }
                    HStack(spacing: 8) {
                        Text("特殊标签")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                        ForEach(Format.allCases, id: \.self) { option in
                            filterButton(option.rawValue, selected: option == format) { format = option }
                        }
                    }
                    .accessibilityIdentifier("catalog-filter-format")
                    HStack {
                        Spacer()
                        Menu {
                            Picker("排序", selection: Binding(get: { activeSort }, set: { sort = $0 })) {
                                ForEach(Sort.allCases.filter { canSortByYear || !$0.usesYear }, id: \.self) { option in
                                    Text(option.rawValue).tag(option)
                                }
                            }
                        } label: {
                            Label(activeSort.rawValue, systemImage: "arrow.up.arrow.down")
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(catalogAccent)
                    .frame(minHeight: 40)

                    if films.isEmpty {
                        EmptyState(icon: "square.grid.2x2", title: "没有符合条件的影片", message: "试试切换栏目或调整筛选。")
                            .padding(.top, 24)
                    } else {
                        FilmGrid(films: films)
                            .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 15)
                .padding(.bottom, 12)
            }
        }
        .background(browseBackground.ignoresSafeArea())
        .navigationTitle("分类")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .onChange(of: selection) { _ in
            filters.removeAll()
            format = .all
        }
    }

    private func filterRow(_ facet: Facet, values: [String], selected: String?) -> some View {
        HStack(spacing: 8) {
            Text(facet.rawValue)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .fixedSize()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    filterButton("全部", selected: selected == nil) { filters[facet] = nil }
                    ForEach(values, id: \.self) { value in
                        filterButton(value, selected: value == selected) { filters[facet] = value }
                    }
                }
            }
            .accessibilityIdentifier("catalog-filter-\(facet.key)")
        }
    }

    private func filterButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? catalogAccent : .primary)
                .padding(.horizontal, 9)
                .frame(minHeight: 30)
                .background(selected ? Color.teal.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

@MainActor
private struct SearchView: View {
    let catalog: Catalog
    @EnvironmentObject private var store: CatalogStore
    @State private var draft = ""
    @State private var query = ""
    @FocusState private var inputFocused: Bool
    @AppStorage("screenlight.searchHistoryBySource") private var saved = Data()
    @AppStorage("screenlight.searchHistory") private var legacySaved = Data()

    var body: some View {
        let matches = catalog.search(query)
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                CatalogBackButton(identifier: "catalog-search-back")
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("输入影片名称", text: $draft)
                        .font(.subheadline)
                        .focused($inputFocused)
                        .submitLabel(.search)
                        .onSubmit { search(draft) }
                        .accessibilityIdentifier("catalog-search-field")
                    if !draft.isEmpty {
                        Button {
                            draft = ""
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("清除搜索词")
                    }
                }
                .padding(.horizontal, 10)
                .frame(minHeight: 35)
                .background(Color(white: 0.94), in: RoundedRectangle(cornerRadius: 10))
                Button("搜索") { search(draft) }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("catalog-submit-search")
            }
            .padding(.leading, 5)
            .padding(.trailing, 15)

            HStack(spacing: 8) {
                Text("当前源")
                    .foregroundStyle(.secondary)
                Text(store.activeHost ?? "内置离线片库")
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                CatalogSourceSettings(title: "换源", compact: true)
                    .accessibilityIdentifier("catalog-change-source")
            }
            .font(.subheadline)
            .padding(.horizontal, 15)
            .padding(.bottom, 3)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if query.isEmpty {
                        let terms = searchHistory.terms
                        if !terms.isEmpty {
                            HStack {
                                Text("搜索历史").font(.headline)
                                Spacer()
                                Button {
                                    saveSearchHistory(SearchHistory())
                                } label: {
                                    Image(systemName: "trash")
                                        .frame(minWidth: 40, minHeight: 38)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("清空搜索历史")
                            }
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), alignment: .leading)]) {
                                ForEach(terms, id: \.self) { term in
                                    Button(term) { search(term) }
                                        .buttonStyle(.bordered)
                                        .tint(.secondary)
                                }
                            }
                        }
                        Text("片库推荐").font(.headline)
                        FilmGrid(films: Array(catalog.search("").prefix(12)))
                    } else if matches.isEmpty {
                        EmptyState(icon: "magnifyingglass", title: "没有找到影片", message: "试试其他关键词。")
                            .padding(.top, 28)
                    } else {
                        FilmGrid(films: matches)
                    }
                }
                .padding(.horizontal, 15)
                .padding(.bottom, 12)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(.top, 8)
        .background(.white)
        .navigationTitle("搜索")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
    }

    private var histories: [String: SearchHistory] {
        (try? JSONDecoder().decode([String: SearchHistory].self, from: saved)) ?? [:]
    }

    private var searchHistory: SearchHistory {
        if let history = histories[store.sourceID] { return history }
        if store.sourceID == HistoryStorage.demoSourceID,
           let legacy = try? JSONDecoder().decode(SearchHistory.self, from: legacySaved) {
            return legacy
        }
        return SearchHistory()
    }

    private func search(_ text: String) {
        let term = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        draft = term
        query = term
        inputFocused = false
        var history = searchHistory
        history.record(term)
        saveSearchHistory(history)
    }

    private func saveSearchHistory(_ history: SearchHistory) {
        var updated = histories
        updated[store.sourceID] = history
        if let data = try? JSONEncoder().encode(updated) { saved = data }
    }
}

private struct ProfileView: View {
    let films: [Film]
    @AppStorage("screenlight.autoContinue") private var autoContinue = true

    var body: some View {
        List {
            Section {
                ProfileHeader()
            }
            Section {
                NavigationLink {
                    LibraryView(films: films, shelf: .history)
                } label: {
                    Label("最近观看", systemImage: "clock")
                }
                .accessibilityIdentifier("catalog-profile-history")
                NavigationLink {
                    LibraryView(films: films, shelf: .favorites)
                } label: {
                    Label("收藏", systemImage: "bookmark")
                }
                .accessibilityIdentifier("catalog-profile-favorites")
            }
            Section("设置") {
                Toggle(isOn: $autoContinue) {
                    Label("自动播放下一集", systemImage: "play.circle")
                }
                CatalogSourceSettings()
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(browseBackground.ignoresSafeArea())
        .navigationTitle("我的")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .tabBar)
    }
}

private struct LibraryView: View {
    enum Shelf: String, CaseIterable {
        case history = "观看历史"
        case favorites = "收藏"
    }

    let films: [Film]
    @EnvironmentObject private var history: HistoryStore
    @State var shelf: Shelf = .history
    @State private var editing = false
    @State private var selected = Set<Film.ID>()
    @State private var confirmingRemoval = false

    var body: some View {
        let ids = shelf == .history ? history.records.map(\.id) : history.favorites
        let entries = ids.compactMap { id in films.first { $0.id == id } }
        let visibleIDs = Set(entries.map(\.id))
        let subtitles: [Film.ID: String] = shelf == .history
            ? Dictionary(history.records.map { ($0.id, $0.episodeTitle) }, uniquingKeysWith: { first, _ in first })
            : [:]

        VStack(spacing: 12) {
            HStack(spacing: 4) {
                CatalogBackButton(identifier: "catalog-library-back")
                Picker("片单", selection: $shelf) {
                    ForEach(Shelf.allCases, id: \.self) { shelf in
                        Text(shelf.rawValue).tag(shelf)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.trailing, 5)
                libraryActions(hasRecords: !ids.isEmpty, canEdit: !entries.isEmpty)
            }
            .padding(.horizontal, 5)
            if entries.isEmpty {
                if shelf == .history {
                    EmptyState(icon: "clock", title: "暂无观看记录", message: "开始播放后，影片会显示在这里。")
                } else {
                    EmptyState(icon: "bookmark", title: "暂无收藏", message: "在影片详情页可以添加收藏。")
                }
            } else {
                ScrollView {
                    FilmGrid(films: entries, subtitles: subtitles, selectedIDs: editing ? $selected : nil)
                        .padding(.horizontal, 15)
                        .padding(.bottom, 12)
                }
            }
        }
        .padding(.top, 10)
        .background(browseBackground.ignoresSafeArea())
        .navigationTitle("收藏/历史")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if editing, !visibleIDs.isEmpty {
                HStack {
                    Button(selected == visibleIDs ? "取消全选" : "全选") {
                        selected = selected == visibleIDs ? [] : visibleIDs
                    }
                    .accessibilityIdentifier("catalog-library-select-all")
                    Spacer()
                    Button(selected.isEmpty ? "删除" : "删除（\(selected.count)）", role: .destructive) {
                        confirmingRemoval = true
                    }
                    .disabled(selected.isEmpty)
                    .accessibilityIdentifier("catalog-library-delete")
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 17)
                .frame(minHeight: 53)
                .background(.bar)
            }
        }
        .confirmationDialog(editing ? "删除所选项目？" : "清除全部\(shelf.rawValue)？",
                            isPresented: $confirmingRemoval, titleVisibility: .visible) {
            Button(editing ? "删除" : "清除", role: .destructive) {
                let removing = editing ? selected.intersection(ids) : Set(ids)
                if shelf == .history {
                    history.removeRecords(removing)
                } else {
                    history.removeFavorites(removing)
                }
                finishEditing()
            }
        }
        .onChange(of: shelf) { _ in finishEditing() }
    }

    @ViewBuilder
    private func libraryActions(hasRecords: Bool, canEdit: Bool) -> some View {
        if editing {
            Button("完成", action: finishEditing)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityIdentifier("catalog-library-done")
        } else {
            Button {
                confirmingRemoval = true
            } label: {
                Image(systemName: "trash")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("清除")
            .accessibilityIdentifier("catalog-library-clear")
            .disabled(!hasRecords)
            Button {
                editing = true
            } label: {
                Image(systemName: "square.and.pencil")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("编辑")
            .accessibilityIdentifier("catalog-library-edit")
            .disabled(!canEdit)
        }
    }

    private func finishEditing() {
        editing = false
        selected.removeAll()
    }
}

private struct FilmGrid: View {
    let films: [Film]
    var subtitles: [Film.ID: String] = [:]
    var selectedIDs: Binding<Set<Film.ID>>?
    private let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 6, alignment: .top), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            ForEach(films) { film in
                if let selectedIDs {
                    let selected = selectedIDs.wrappedValue.contains(film.id)
                    Button {
                        if selected {
                            selectedIDs.wrappedValue.remove(film.id)
                        } else {
                            selectedIDs.wrappedValue.insert(film.id)
                        }
                    } label: {
                        card(film, selection: selected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("catalog-select-film-\(film.id)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                } else {
                    NavigationLink {
                        FilmDetail(film: film)
                    } label: {
                        card(film, selection: nil)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("catalog-film-\(film.id)")
                }
            }
        }
    }

    private func card(_ film: Film, selection: Bool?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            PosterView(film: film, aspect: 0.73, radius: 7)
                .overlay(alignment: .topTrailing) {
                    if let selection {
                        Image(systemName: selection ? "checkmark.circle.fill" : "circle")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .teal)
                            .font(.title3)
                            .padding(7)
                            .background(.black.opacity(0.55), in: Circle())
                            .padding(4)
                            .accessibilityHidden(true)
                    }
                }
            Text(film.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
            if let subtitle = subtitles[film.id] ?? film.remarks {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
    }
}

struct PosterView: View {
    let film: Film
    var aspect = 16.0 / 10.0
    var radius: CGFloat = 12
    private let tones = [
        Color(red: 0.13, green: 0.42, blue: 0.47),
        Color(red: 0.23, green: 0.33, blue: 0.62),
        Color(red: 0.48, green: 0.29, blue: 0.53)
    ]

    var body: some View {
        GeometryReader { geometry in
            Group {
                if let name = film.poster, let image = UIImage(named: name) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let url = film.posterURL {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            placeholder
                        }
                    }
                } else {
                    placeholder
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .aspectRatio(aspect, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        LinearGradient(colors: [tones[abs(film.id % tones.count)], Color(white: 0.13)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Image(systemName: "film")
                    .font(.title2)
                    .foregroundStyle(.white.opacity(0.75))
            }
    }
}

struct EmptyState: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.largeTitle)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title).font(.headline)
            Text(message).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
