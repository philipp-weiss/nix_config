let
  prefix = "10.42.0";
  mask = "24";
in
{
  subnet = "${prefix}.0/${mask}";
  interfaceAddress = peer: "${peer.address}/${mask}";
  port = 51820;
  endpointHost = "wireguard.pweiss.org";
  # Larger packets can stall SSH key exchange on the WSL path.
  mtu = 1280;

  peers = {
    bastion = {
      address = "${prefix}.1";
      publicKey = "fV8gh4dAemQPTkaY6ilyeB+wniPHZAHtE+6bv/Kf41U=";
    };
    nuc = {
      address = "${prefix}.2";
      publicKey = "BKNkYpqKg85eW75N7R/11PRTq8PT0WDAQbj30j+rqgw=";
    };
    wsl = {
      address = "${prefix}.3";
      publicKey = "Kq0pFTrJ8UxONdA02hvqRM4UTIIRF42hZWitjS/GPzw=";
    };
    phone = {
      address = "${prefix}.10";
      publicKey = "mblrjxYiroKE66ZzzZ4/oteUfNiX1YxgCCz+y4qM7wY=";
    };
  };
}
