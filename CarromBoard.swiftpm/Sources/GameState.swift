import Foundation
import Combine

/// Game states following the FSM design
enum GameState: Equatable {
    case menu
    case setup
    case aiming
    case shooting
    case checkPocket
    case scoring(points: Int)
    case nextTurn
    case gameOver(winner: Player)
}

/// Player representation
enum Player: Int, CaseIterable {
    case player1 = 1
    case player2 = 2

    var coinColor: CoinColor {
        self == .player1 ? .white : .black
    }

    var displayName: String {
        "Player \(rawValue)"
    }

    var opponent: Player {
        self == .player1 ? .player2 : .player1
    }
}

/// Coin colors
enum CoinColor: String {
    case white
    case black
    case queen
}

/// Coin entity data
struct CoinData: Identifiable, Equatable {
    let id: UUID
    let color: CoinColor
    var isPocketed: Bool

    var points: Int {
        switch color {
        case .white, .black: return 1
        case .queen: return 3
        }
    }
}

/// Game Manager - handles all game logic and state
@MainActor
class GameManager: ObservableObject {
    // MARK: - Published Properties
    @Published var gameState: GameState = .menu
    @Published var currentPlayer: Player = .player1
    @Published var player1Score: Int = 0
    @Published var player2Score: Int = 0
    @Published var coins: [CoinData] = []
    @Published var queenPocketedBy: Player? = nil
    @Published var queenNeedsCover: Bool = false
    @Published var lastPocketedPoints: Int = 0
    @Published var showTurnIndicator: Bool = false
    @Published var strikerPocketed: Bool = false

    // Constants
    static let winningScore = 19
    static let whiteCoinsCount = 9
    static let blackCoinsCount = 9

    // MARK: - Initialization
    init() {
        setupCoins()
    }

    // MARK: - Game Flow
    func startGame() {
        resetGame()
        gameState = .setup

        // Auto-transition to aiming after setup
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.gameState = .aiming
            self?.showTurnIndicator = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.showTurnIndicator = false
            }
        }
    }

    func resetGame() {
        player1Score = 0
        player2Score = 0
        currentPlayer = .player1
        queenPocketedBy = nil
        queenNeedsCover = false
        strikerPocketed = false
        setupCoins()
    }

    private func setupCoins() {
        coins = []

        // Create white coins
        for _ in 0..<Self.whiteCoinsCount {
            coins.append(CoinData(id: UUID(), color: .white, isPocketed: false))
        }

        // Create black coins
        for _ in 0..<Self.blackCoinsCount {
            coins.append(CoinData(id: UUID(), color: .black, isPocketed: false))
        }

        // Create queen
        coins.append(CoinData(id: UUID(), color: .queen, isPocketed: false))
    }

    // MARK: - Shooting
    func startShooting() {
        gameState = .shooting
    }

    func finishShooting() {
        gameState = .checkPocket
    }

    // MARK: - Pocket Handling
    func pocketCoin(_ coinId: UUID) {
        guard let index = coins.firstIndex(where: { $0.id == coinId }) else { return }

        let coin = coins[index]
        guard !coin.isPocketed else { return }

        coins[index].isPocketed = true

        // Handle queen separately
        if coin.color == .queen {
            queenPocketedBy = currentPlayer
            queenNeedsCover = true
            return
        }

        // Check if this covers the queen
        if queenNeedsCover && coin.color == currentPlayer.coinColor {
            // Queen covered successfully
            addScore(for: currentPlayer, points: 3)
            queenNeedsCover = false
        }

        // Add points for the pocketed coin
        addScore(for: currentPlayer, points: coin.points)
    }

    func pocketStriker() {
        strikerPocketed = true
    }

    // MARK: - Scoring
    private func addScore(for player: Player, points: Int) {
        switch player {
        case .player1:
            player1Score += points
        case .player2:
            player2Score += points
        }
        lastPocketedPoints = points
    }

    func currentScore(for player: Player) -> Int {
        switch player {
        case .player1: return player1Score
        case .player2: return player2Score
        }
    }

    // MARK: - Turn Management
    func checkTurnEnd(pocketedAny: Bool) {
        // If striker was pocketed, it's a foul
        if strikerPocketed {
            handleFoul()
            return
        }

        // If queen needs cover but wasn't covered, return queen
        if queenNeedsCover && !pocketedAny {
            returnQueen()
        }

        // Check for winner
        if let winner = checkWinner() {
            gameState = .gameOver(winner: winner)
            return
        }

        // If pocketed a valid coin, continue turn; otherwise switch
        if !pocketedAny {
            switchTurn()
        } else {
            gameState = .aiming
        }
    }

    private func handleFoul() {
        strikerPocketed = false

        // If queen was pocketed this turn, return it
        if queenNeedsCover {
            returnQueen()
        }

        switchTurn()
    }

    private func returnQueen() {
        if let index = coins.firstIndex(where: { $0.color == .queen }) {
            coins[index].isPocketed = false
        }
        queenPocketedBy = nil
        queenNeedsCover = false
    }

    private func switchTurn() {
        currentPlayer = currentPlayer.opponent
        gameState = .nextTurn

        // Show turn indicator
        showTurnIndicator = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.showTurnIndicator = false
            self?.gameState = .aiming
        }
    }

    private func checkWinner() -> Player? {
        // Check if all coins of a color are pocketed
        let whitePocketed = coins.filter { $0.color == .white && $0.isPocketed }.count
        let blackPocketed = coins.filter { $0.color == .black && $0.isPocketed }.count

        if whitePocketed == Self.whiteCoinsCount && player1Score >= Self.winningScore {
            return .player1
        }
        if blackPocketed == Self.blackCoinsCount && player2Score >= Self.winningScore {
            return .player2
        }

        // Also check if someone reached winning score
        if player1Score >= Self.winningScore {
            return .player1
        }
        if player2Score >= Self.winningScore {
            return .player2
        }

        return nil
    }

    // MARK: - State Queries
    var remainingCoins: Int {
        coins.filter { !$0.isPocketed }.count
    }

    func remainingCoins(of color: CoinColor) -> Int {
        coins.filter { $0.color == color && !$0.isPocketed }.count
    }

    func returnToMenu() {
        gameState = .menu
    }
}
