package fee

type Repository interface{ Charge() error }
