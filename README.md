# 📚 Bookpass - On-Chain Book Lending

> Community libraries with NFT-style checkouts on the Stacks blockchain

## 🚀 Overview

Bookpass is a decentralized book lending system that enables community libraries to manage their book collections on-chain. Users can checkout books using NFT-style transactions, with automated late fee handling and lending period management.

## ✨ Features

- 🏛️ **Library Registration**: Communities can register as libraries and manage their book collections
- 📖 **Book Management**: Add books with title, author, and ISBN tracking
- 🎫 **NFT Checkouts**: Unique checkout tokens for each book borrowing
- ⏰ **Automated Due Dates**: Built-in lending period management (default: 144 blocks)
- 💰 **Late Fee System**: Automated late fee collection for overdue books
- 📊 **Analytics**: Track borrowing history and library statistics
- 🔒 **Secure**: Blockchain-based ownership and transaction verification

## 🛠️ Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Stacks wallet for testing

### Installation

1. Clone the repository:
```bash
git clone https://github.com/yourusername/bookpass.git
cd bookpass
```

2. Install dependencies:
```bash
npm install
```

3. Run tests:
```bash
clarinet test
```

## 📝 Usage

### For Libraries

#### 1. Register Your Library 🏛️
```clarity
(contract-call? .bookpass register-library "Community Library")
```

#### 2. Add Books to Collection 📚
```clarity
(contract-call? .bookpass add-book "The Great Gatsby" "F. Scott Fitzgerald" "978-0-7432-7356-5")
```

#### 3. Deactivate Library (if needed) 🔒
```clarity
(contract-call? .bookpass deactivate-library)
```

### For Borrowers

#### 1. Checkout a Book 📖
```clarity
(contract-call? .bookpass checkout-book u1)
```

#### 2. Return a Book ✅
```clarity
(contract-call? .bookpass return-book u1)
```

#### 3. Pay Late Fee 💰
```clarity
(contract-call? .bookpass pay-late-fee u1)
```

### Read-Only Functions 👀

#### Check Book Availability
```clarity
(contract-call? .bookpass is-book-available u1)
```

#### Get User's Checkouts
```clarity
(contract-call? .bookpass get-user-checkouts 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

#### Check if Checkout is Overdue
```clarity
(contract-call? .bookpass is-checkout-overdue u1)
```

## 🔧 Configuration

### Admin Functions (Contract Owner Only)

#### Update Lending Period
```clarity
(contract-call? .bookpass update-lending-period u288) ;; 288 blocks ≈ 2 days
```

#### Update Late Fee
```clarity
(contract-call? .bookpass update-late-fee u2000000) ;; 2 STX
```

## 📊 Data Structure

### Library
- `name`: Library name (max 50 characters)
- `active`: Whether library is currently active
- `total-books`: Number of books in collection

### Book
- `title`: Book title (max 100 characters)
- `author`: Author name (max 50 characters)
- `isbn`: ISBN number (max 20 characters)
- `library`: Library principal that owns the book
- `available`: Whether book is available for checkout
- `total-checkouts`: Total number of times book has been checked out

### Checkout
- `book-id`: ID of the checked out book
- `borrower`: Principal who borrowed the book
- `library`: Library that owns the book
- `checkout-block`: Block height when book was checked out
- `due-block`: Block height when book is due
- `returned`: Whether book has been returned
- `late-fee-paid`: Whether late fee has been paid (if applicable)

## 🧪 Testing

Run the test suite:
```bash
clarinet test
```

Test specific functions:
```bash
clarinet console
```

## 🔐 Security Features

- ✅ Principal-based access control
- ✅ Input validation for all functions
- ✅ Overflow protection for numeric operations
- ✅ State consistency checks
- ✅ Fee payment verification

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add some amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

## 🌟 Acknowledgments

- Built with [Clarity](https://clarity-lang.org/) smart contract language
- Powered by [Stacks](https://stacks.co/) blockchain
- Inspired by community-driven library systems

## 📝 Community-Driven Book Review System

### What This Brings to Bookpass
This enhancement transforms our on-chain library into a vibrant community platform where readers share authentic experiences and discover their next great read through peer recommendations.

### Core Innovation
- **Social Discovery Engine**: Users find books through community ratings rather than just availability
- **Reputation-Driven Quality**: Reviewer credibility systems ensure authentic, helpful reviews
- **Decentralized Moderation**: Community flagging with library oversight maintains content standards
- **Incentivized Participation**: Token rewards encourage thoughtful review contributions

### Technical Architecture
**New Standalone Contract**: `BookReviews.clar` operating independently alongside existing Bookpass functionality

**Smart Features Delivered**:
- **Verified Reviews**: Only borrowers who've returned books can review (authenticity guarantee)
- **Aggregate Intelligence**: Real-time rating averages with detailed star distributions
- **Community Self-Policing**: Helpful voting and flagging systems with automatic thresholds
- **Reputation Economics**: Reviewer scores increase with helpful votes and quality contributions
- **Flexible Moderation**: Libraries can approve/hide flagged content as needed

### User Experience Enhancement
**For Readers**: Discover highly-rated books, read authentic borrower experiences, contribute to community knowledge
**For Libraries**: Gain insights into collection quality, moderate community content, attract users through social features
**For Reviewers**: Build reputation through helpful contributions, earn rewards for quality reviews

### Quality Assurance
- **Comprehensive Validation**: Rating bounds, review length limits, duplicate prevention
- **Security First**: Principal-based authorization, input sanitization, state consistency
- **Performance Optimized**: Efficient data structures supporting high-volume review activity
- **Future-Ready**: Extensible architecture for advanced features like recommendation algorithms

This social layer creates network effects that increase platform stickiness while maintaining the simplicity and reliability that makes Bookpass special.
