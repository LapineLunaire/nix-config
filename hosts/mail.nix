# Outgoing service mail and the addresses that services use.
{
  smtp = {
    host = "smtp.protonmail.ch";
    # Submission with STARTTLS.
    port = "587";
    # The SMTP account, also the sender address.
    user = "noreply@lunaire.eu";
  };
  # Recipient of service alerts and failure mail.
  alertEmail = "carmilla@lunaire.eu";
  # Account email for ACME certificate registration.
  acmeEmail = "certs@lunaire.eu";
}
